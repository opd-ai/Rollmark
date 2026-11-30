//
//  Untitled6App.swift
//  Untitled6
//
//  Created by Neel Makhecha on 9/5/25.
//

import SwiftUI

@main
struct Untitled6App: App {
    @UIApplicationDelegateAdaptor(RollmarkAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RollsView()
        }
    }
}
