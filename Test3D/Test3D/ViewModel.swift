//
//  ViewModel.swift
//  Test3D
//
//  Created by  Alexander Fedoseev on 07.11.2026.
//

import Foundation

protocol ViewModelProtocol: AnyObject {

    var model: SceneModel { get }
    var index: Int { get }
    var size: Int { get }

    var onError: ((String) -> Void)? { get set }
    var onUpdate: (() -> Void)? { get set }

    func next()
    func prev()
}

final class ViewModel: ViewModelProtocol {

    var model: SceneModel = DataSource.models[0]
    var index: Int
    var size: Int

    var onError: ((String) -> Void)?
    var onUpdate: (() -> Void)?
    
    init() {
        self.index = 0
        self.size = DataSource.models.count
    }

    func next() {
        if index < DataSource.models.count - 1 {
            index += 1
            model = DataSource.models[index]
            onUpdate?()
        }
    }
    
    func prev() {
        if index > 0 {
            index -= 1
            model = DataSource.models[index]
            onUpdate?()
        }
    }
}
