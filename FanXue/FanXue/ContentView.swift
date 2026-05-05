//
//  ContentView.swift
//  reader
//
//  Created by depin2 on 2026/1/16.
//
import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0
    
    init() {
        // 修正 iOS 15 TabBar 透明问题
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            
            // 1. 书架
            BookshelfView()
                .tabItem {
                    Image(systemName: selectedTab == 0 ? "books.vertical.fill" : "books.vertical")
                    Text("书架")
                }
                .tag(0)
            
            // 2. 精选
            FeaturedView()
                .tabItem {
                    Image(systemName: "sparkles")
                    Text("精选")
                }
                .tag(1)
            
            // 3. 福利
            WelfareView()
                .tabItem {
                    Image(systemName: selectedTab == 2 ? "gift.fill" : "gift")
                    Text("福利")
                }
                .tag(2)
            
            // 4. 我的 - 关键修改：传入 selectedTab 的绑定
            ProfileView(mainTabSelection: $selectedTab)
                .tabItem {
                    Image(systemName: selectedTab == 3 ? "person.fill" : "person")
                    Text("我的")
                }
                .tag(3)
        }
        .accentColor(.blue)
    }
}
