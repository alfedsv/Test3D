//
//  DataSource.swift
//  Test3D
//
//  Created by  Alexander Fedoseev on 03.12.2026.
//

import Foundation

struct DataSource {
    static let models: [SceneModel] = [
        SceneModel(id: 30, name: "30a", title: "Отжимание с поднятой ногой",
                   radiusOrbitMul: 2.0, azimuth: .pi / 8, elevation: 0, scaledCenterMulX: 0, scaledCenterMulY: -0.1, scaledCenterMulZ: 0),
        SceneModel(id: 48, name: "48a", title: "Отжимание в вертикальной стойке на руках",
                   radiusOrbitMul: 2.0, azimuth: .pi / 8, elevation: 0, scaledCenterMulX: 0, scaledCenterMulY: 0.1, scaledCenterMulZ: 0),
        SceneModel(id: 49, name: "49a", title: "Отжимание Полет",
                   radiusOrbitMul: 2.0, azimuth: .pi / 8, elevation: 0, scaledCenterMulX: 0, scaledCenterMulY: -0.1, scaledCenterMulZ: 0),
        SceneModel(id: 50, name: "50a", title: "Отжимание с паузой в нижней точке",
                   radiusOrbitMul: 2.0, azimuth: .pi / 8, elevation: 0, scaledCenterMulX: 0, scaledCenterMulY: -0.1, scaledCenterMulZ: 0),
        SceneModel(id: 51, name: "51a", title: "Отжимание 3 счета вниз и 1 вверх",
                   radiusOrbitMul: 2.0, azimuth: .pi / 8, elevation: 0, scaledCenterMulX: 0, scaledCenterMulY: -0.1, scaledCenterMulZ: 0),
        SceneModel(id: 52, name: "52a", title: "Отжимание 1 счет вниз и 3 вверх",
                   radiusOrbitMul: 2.0, azimuth: .pi / 8, elevation: 0, scaledCenterMulX: 0, scaledCenterMulY: -0.1, scaledCenterMulZ: 0),
        SceneModel(id: 53, name: "53a", title: "Отжимание половина амплитуды вверху + полная амплитуда",
                   radiusOrbitMul: 2.0, azimuth: .pi / 8, elevation: 0, scaledCenterMulX: 0, scaledCenterMulY: -0.1, scaledCenterMulZ: 0),
        SceneModel(id: 54, name: "54a", title: "Отжимание половина амплитуды внизу + полная амплитуда",
                   radiusOrbitMul: 2.0, azimuth: .pi / 8, elevation: 0, scaledCenterMulX: 0, scaledCenterMulY: -0.1, scaledCenterMulZ: 0)
    ]
}
