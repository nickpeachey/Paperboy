//
//  MainMenuView.swift
//  Paperboy
//
//  Title screen and navigation hub.
//

import SwiftUI

struct MainMenuView: View {
    let profile: PlayerProfile
    @State private var showLeaderboard = false

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [Color(red: 0.15, green: 0.45, blue: 0.75),
                                        Color(red: 0.05, green: 0.15, blue: 0.35)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()

                VStack(spacing: 28) {
                    Spacer()

                    VStack(spacing: 6) {
                        Text("🚲📰")
                            .font(.system(size: 64))
                        Text("Delivery Rush")
                            .font(.system(size: 44, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Ride • Deliver • Rise")
                            .font(.headline)
                            .foregroundStyle(.white.opacity(0.8))
                    }

                    Spacer()

                    VStack(spacing: 16) {
                        NavigationLink {
                            NeighborhoodSelectView(profile: profile)
                        } label: {
                            menuLabel("Play", systemImage: "play.fill", tint: .green)
                        }

                        NavigationLink {
                            GarageView(profile: profile)
                        } label: {
                            menuLabel("Garage", systemImage: "bicycle", tint: .orange)
                        }

                        NavigationLink {
                            SettingsView(profile: profile)
                        } label: {
                            menuLabel("Settings", systemImage: "gearshape.fill", tint: .gray)
                        }

                        Button {
                            showLeaderboard = true
                        } label: {
                            menuLabel("Leaderboards", systemImage: "trophy.fill", tint: .yellow)
                        }
                    }
                    .padding(.horizontal, 40)

                    Spacer()

                    WalletBar(profile: profile)
                        .padding(.bottom)
                }
            }
            .sheet(isPresented: $showLeaderboard) {
                GameCenterDashboardView()
                    .ignoresSafeArea()
            }
        }
        .dynamicTypeSize(profile.largeText ? .accessibility2 : .large)
        .onAppear {
            // Mirror persisted audio preferences and start the title music.
            AudioManager.shared.isSoundEnabled = profile.soundEnabled
            AudioManager.shared.isMusicEnabled = profile.musicEnabled
            AudioManager.shared.playMusic(.menu)
        }
    }

    private func menuLabel(_ title: String, systemImage: String, tint: Color) -> some View {
        HStack {
            Image(systemName: systemImage)
            Text(title)
            Spacer()
        }
        .font(.title2.bold())
        .foregroundStyle(.white)
        .padding()
        .background(tint.opacity(0.9), in: RoundedRectangle(cornerRadius: 16))
    }
}
