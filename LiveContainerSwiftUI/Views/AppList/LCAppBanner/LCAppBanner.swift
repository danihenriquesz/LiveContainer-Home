//
//  LCAppBanner.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/8/21.
//

// Modified for LiveContainer Home on 2026-12-17.
import Foundation
import SwiftUI
import UIKit

protocol LCAppBannerDelegate {
    func editAppearance(of model: LCAppModel)
    func removeApp(app: LCAppModel)
    func installMdm(data: Data)
    func openNavigationView(view: AnyView)
    func promptForGeneratedIconStyle() async -> GeneratedIconStyle?
}

struct LCAppBanner: UIViewControllerRepresentable {
    var delegate: LCAppBannerDelegate

    @ObservedObject var model: LCAppModel
    @ObservedObject private var looks = LCHomeLooks.shared

    @AppStorage("dynamicColors", store: LCUtils.appGroupUserDefault) private var dynamicColors = true
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false
    @AppStorage("LCLaunchInMultitaskMode") private var globalMultitask = false

    private let homePin: LCHomePin?

    init(appModel: LCAppModel, delegate: LCAppBannerDelegate, homePin: LCHomePin? = nil) {
        self.homePin = homePin
        _model = ObservedObject(wrappedValue: appModel)
        self.delegate = delegate
    }

    private var config: LCAppBannerConfiguration {
        LCAppBannerConfiguration(model: model, dynamicColors: dynamicColors, darkModeIcon: darkModeIcon,
                                 multitask: model.launchesInMultitask(global: globalMultitask))
    }

    func makeUIViewController(context: Context) -> UIViewController {
        return LCAppBannerViewController(delegate: delegate, config: config, homePin: homePin)
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        guard let viewController = uiViewController as? LCAppBannerViewController else {
            return
        }
        viewController.homePin = homePin
        viewController.update(config)
    }

    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: UIViewController, context: Context) -> CGSize? {
        guard let width = proposal.width else {
            return nil
        }
        return CGSize(width: width, height: homePin == nil ? LCAppBannerRootView.bannerHeight : width)
    }
}
