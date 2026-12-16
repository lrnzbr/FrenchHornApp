//
//  ContentView.swift
//  FrenchHornApp
//
//  Created by Lorenzo Brown on 8/29/22.
//

import SwiftUI

struct ContentView: View {
    @AppStorage("adagio.appearance") private var appearanceID = AdagioAppearance.system.rawValue
    @State private var opening = SplashScreen.movie

    var body: some View {
        ZStack {
            if let opening {
                SplashScreen(movie: opening) {
                    withAnimation(.easeInOut(duration: 0.7)) { self.opening = nil }
                }
                .transition(.opacity)
                .zIndex(1)
            } else {
                // Built only once the opening ends, so no tool claims the audio session during it.
                ChooseYourHorn()
                    .transition(.identity)
            }
        }
        .tint(AdagioTheme.Colors.accent)
        .foregroundColor(AdagioTheme.Colors.ink)
        .preferredColorScheme((AdagioAppearance(rawValue: appearanceID) ?? .system).colorScheme)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
