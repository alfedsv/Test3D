//
//  AnimationView.swift
//  Test3D
//
//  Created by  Alexander Fedoseev on 07.11.2026.
//


import UIKit
import RealityKit
import simd

final class AnimationView: UIView {

    // MARK: - Private UI

    private let arView = ARView(
        frame: .zero,
        cameraMode: .nonAR,
        automaticallyConfigureSession: false
    )

    // MARK: - Scene graph

    private let sceneAnchor = AnchorEntity()
    private let pivotEntity = Entity()
    private let cameraEntity = Entity()
    private let modelContainer = Entity()

    //private let floorEntity = ModelEntity()

    private let keyLight: DirectionalLight = {
        let light = DirectionalLight()
        light.light.color = .white
        light.light.intensity = 5000
        light.shadow = DirectionalLightComponent.Shadow()
        light.shadow?.maximumDistance = 50
        light.orientation = simd_quatf(angle: -.pi / 4, axis: [1, 0, 0])
            * simd_quatf(angle: .pi / 6, axis: [0, 1, 0])
        return light
    }()

    private var currentModelRoot: Entity?

    // MARK: - State

    private var hasSetUpCamera = false
    private var transitionToken = UUID()

    private var currentSceneModel: SceneModel?
    private var currentScaledCenter = SIMD3<Float>(repeating: 0)
    private var currentScaledRadius: Float = 0
    private var currentScaledFloorY: Float = 0

    private var cameraAzimuthOffset: Float = 0
    private var cameraElevationAbsolute: Float?

    private(set) var elevationRange: ClosedRange<Float> = (-.pi / 2)...(.pi / 2)
    private(set) var currentElevation: Float = 0

    // MARK: - Animation speed

    /// Активные контроллеры воспроизведения, чтобы можно было менять скорость на лету.
    private var activePlaybackControllers: [AnimationPlaybackController] = []

    /// Текущее значение скорости (для сохранения при повторных запусках).
    private(set) var currentAnimationSpeed: Float = 1.0

    var effectiveAzimuth: Float {
        (currentSceneModel?.azimuth ?? 0) + cameraAzimuthOffset
    }

    var onElevationRangeChanged: ((ClosedRange<Float>, Float) -> Void)?

    // MARK: - Callbacks

    /// Единый канал для всех ошибок (загрузка, кеш, формат и т.д.).
    /// Всегда вызывается на главном потоке.
    var onError: ((String) -> Void)?

    // MARK: - Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear
        arView.backgroundColor = .clear
        arView.environment.background = .color(.clear)
        arView.renderOptions.insert(.disableGroundingShadows)

        arView.scene.addAnchor(sceneAnchor)

        pivotEntity.position = .zero
        sceneAnchor.addChild(pivotEntity)

        cameraEntity.components.set(PerspectiveCameraComponent())
        pivotEntity.addChild(cameraEntity)

        sceneAnchor.addChild(modelContainer)

        setupFloor()

        sceneAnchor.addChild(keyLight)

        addSubview(arView)
        arView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            arView.topAnchor.constraint(equalTo: topAnchor),
            arView.leadingAnchor.constraint(equalTo: leadingAnchor),
            arView.trailingAnchor.constraint(equalTo: trailingAnchor),
            arView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    private func setupFloor() {
        let mesh = MeshResource.generateBox(size: SIMD3<Float>(1, 0.02, 1))
        let material = SimpleMaterial(
            color: UIColor(white: 0.55, alpha: 1.0),
            roughness: 0.9,
            isMetallic: false
        )
        //floorEntity.model = ModelComponent(mesh: mesh, materials: [material])
        //floorEntity.isEnabled = false
        //sceneAnchor.addChild(floorEntity)
    }

    // MARK: - Reset

    func reset() {
        transitionToken = UUID()
        stopAllActiveAnimations()
        currentModelRoot?.removeFromParent()
        currentModelRoot = nil
        hasSetUpCamera = false
        currentSceneModel = nil
        currentScaledCenter = .zero
        currentScaledRadius = 0
        currentScaledFloorY = 0
        cameraAzimuthOffset = 0
        cameraElevationAbsolute = nil
        currentAnimationSpeed = 1.0
        //floorEntity.isEnabled = false
    }

    // MARK: - Preload

    func preload(scenes: [SceneModel], completion: (() -> Void)? = nil) {
        let names = Set(scenes.map(\.name))
        SceneCache.shared.preload(names: names) { [weak self] in
            guard let self = self else { return }

            let missing = names.filter { SceneCache.shared.scene(named: $0) == nil }
            if !missing.isEmpty {
                let list = missing.sorted().joined(separator: ", ")
                self.reportError("""
                Не удалось загрузить сцены из бандла: \(list).
                Проверьте, что файлы добавлены в Target → Build Phases → Copy Bundle Resources, и что имена совпадают с именами в коде (без расширения).
                """)
            }
            completion?()
        }
    }

    // MARK: - Play

    /// Запуск сцены.
    /// - Parameters:
    ///   - exerciseScene: модель сцены.
    ///   - loop: зацикливать ли анимацию.
    ///   - completion: вызывается после старта.
    func play(scene exerciseScene: SceneModel, loop: Bool = true, completion: (() -> Void)? = nil) {
        let token = UUID()
        transitionToken = token

        guard let cached = SceneCache.shared.scene(named: exerciseScene.name) else {
            reportError("""
            Сцена «\(exerciseScene.name)» отсутствует в кеше.
            Убедитесь, что она была предзагружена и имя в `SceneModel.name` совпадает с именем файла в бандле (без расширения).
            """)
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.transitionToken == token else { return }
                completion?()
            }
            return
        }

        // Останавливаем и очищаем предыдущие анимации
        stopAllActiveAnimations()

        let model = cached.clone(recursive: true)

        // ── Нормализация масштаба ────────────────────────────────
        // Каждая модель нормализуется до высоты 2.0 независимо от предыдущих.
        // Это гарантирует, что внешний файл произвольного размера не унаследует
        // масштаб от бандловой сцены.
        let initialBounds = model.visualBounds(relativeTo: nil)
        let initialHeight = initialBounds.max.y - initialBounds.min.y
        let desiredHeight: Float = 2.0
        let scale: Float = initialHeight > 0 ? desiredHeight / initialHeight : 1.0
        model.scale = SIMD3<Float>(repeating: scale)

        model.isEnabled = false

        let bounds = model.visualBounds(relativeTo: nil)
        let center = (bounds.min + bounds.max) / 2
        let size = bounds.max - bounds.min
        let radius = simd_length(size) / 2

        currentSceneModel = exerciseScene
        currentScaledCenter = center
        currentScaledRadius = radius
        currentScaledFloorY = bounds.min.y

        /*let floorExtent = max(size.x, size.z) * 2.0
        let floorThickness: Float = 0.02
        floorEntity.position = SIMD3<Float>(
            center.x,
            bounds.min.y - floorThickness / 2,
            center.z
        )
        floorEntity.scale = SIMD3<Float>(floorExtent, 1, floorExtent)
        floorEntity.isEnabled = true*/

        currentModelRoot?.removeFromParent()
        modelContainer.addChild(model)
        currentModelRoot = model

        model.isEnabled = true

        playAllAnimations(in: model, loop: loop, speed: exerciseScene.animationSpeed)

        if !hasSetUpCamera {
            hasSetUpCamera = true
        }
        updateElevationRange(for: exerciseScene)
        updateCameraPosition()

        if let completion = completion {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.transitionToken == token else { return }
                completion()
            }
        }
    }

    // MARK: - Animation speed (on the fly)

    /// Меняет скорость уже запущенных анимаций без перезапуска.
    /// Значение сохраняется и применяется к активным контроллерам.
    func setAnimationSpeed(_ speed: Float) {
        currentAnimationSpeed = speed
        for controller in activePlaybackControllers where controller.isValid {
            controller.speed = speed
        }
    }

    // MARK: - Private animation helpers

    private func playAllAnimations(in entity: Entity, loop: Bool, speed: Float) {
        // На всякий случай останавливаем анимации на этой сущности
        entity.stopAllAnimations()

        for animation in entity.availableAnimations {
            let toPlay = loop ? animation.repeat(duration: .infinity) : animation

            let controller = entity.playAnimation(toPlay)
            controller.speed = speed
            activePlaybackControllers.append(controller)
        }

        for child in entity.children {
            playAllAnimations(in: child, loop: loop, speed: speed)
        }
    }

    private func stopAllActiveAnimations() {
        for controller in activePlaybackControllers where controller.isValid {
            controller.stop()
        }
        activePlaybackControllers.removeAll()

        currentModelRoot?.stopAllAnimations()
    }

    // MARK: - Error reporting

    /// Гарантирует, что `onError` будет вызван на главном потоке.
    private func reportError(_ message: String) {
        if Thread.isMainThread {
            onError?(message)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.onError?(message)
            }
        }
    }

    // MARK: - Lighting

    func setKeyLightIntensity(_ intensity: Float) {
        keyLight.light.intensity = intensity
    }

    var keyLightIntensity: Float {
        keyLight.light.intensity
    }

    // MARK: - Elevation range

    private func updateElevationRange(for scene: SceneModel) {
        let lookAtTarget = SIMD3<Float>(
            currentScaledCenter.x + currentScaledRadius * scene.scaledCenterMulX,
            currentScaledCenter.y + currentScaledRadius * scene.scaledCenterMulY,
            currentScaledCenter.z + currentScaledRadius * scene.scaledCenterMulZ
        )
        let radiusOrbit = currentScaledRadius * scene.radiusOrbitMul
        let safeRadiusOrbit = max(radiusOrbit, 0.0001)

        let sinMin = (currentScaledFloorY - lookAtTarget.y) / safeRadiusOrbit
        let minElevation: Float
        if sinMin <= -1 {
            minElevation = -.pi / 2
        } else if sinMin >= 1 {
            minElevation = .pi / 2
        } else {
            minElevation = asin(sinMin)
        }

        let newRange = minElevation...(.pi / 2)
        elevationRange = newRange

        let rawElevation = cameraElevationAbsolute ?? scene.elevation
        let clamped = min(newRange.upperBound, max(newRange.lowerBound, rawElevation))
        currentElevation = clamped

        onElevationRangeChanged?(newRange, clamped)
    }

    // MARK: - Camera orbit

    func setCameraAzimuthOffset(_ azimuthOffset: Float) {
        cameraAzimuthOffset = azimuthOffset
        updateCameraPosition()
    }

    func resetCameraAzimuthOffset() {
        cameraAzimuthOffset = 0
        updateCameraPosition()
    }

    func setCameraElevation(_ elevation: Float) {
        let clamped = min(elevationRange.upperBound, max(elevationRange.lowerBound, elevation))
        currentElevation = clamped
        cameraElevationAbsolute = clamped
        updateCameraPosition()
    }

    private func updateCameraPosition() {
        guard let scene = currentSceneModel else { return }

        let effectiveAzimuth = scene.azimuth + cameraAzimuthOffset
        let effectiveElevation = min(
            elevationRange.upperBound,
            max(elevationRange.lowerBound, currentElevation)
        )

        let lookAtTarget = SIMD3<Float>(
            currentScaledCenter.x + currentScaledRadius * scene.scaledCenterMulX,
            currentScaledCenter.y + currentScaledRadius * scene.scaledCenterMulY,
            currentScaledCenter.z + currentScaledRadius * scene.scaledCenterMulZ
        )
        let radiusOrbit = currentScaledRadius * scene.radiusOrbitMul

        pivotEntity.position = lookAtTarget
        pivotEntity.orientation = simd_quatf(angle: effectiveAzimuth, axis: [0, 1, 0])

        cameraEntity.position = SIMD3<Float>(
            0,
            radiusOrbit * sin(effectiveElevation),
            radiusOrbit * cos(effectiveElevation)
        )
        cameraEntity.orientation = simd_quatf(angle: -effectiveElevation, axis: [1, 0, 0])
    }
}
