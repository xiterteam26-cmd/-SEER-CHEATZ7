import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0
    @State private var searchText = ""

    private let items = [
        AppFile(title: "Aim Drag", detail: "File managed by administrator", version: "1.0", enabled: false),
        AppFile(title: "Aim Body", detail: "File managed by administrator", version: "1.0", enabled: false)
    ]

    var body: some View {
        ZStack {
            Color(red: 0.035, green: 0.045, blue: 0.075).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if selectedTab == 0 {
                    filesPage
                } else {
                    accountPage
                }
                bottomBar
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("SEER").font(.system(size: 29, weight: .black, design: .rounded)).foregroundStyle(.cyan)
                Text("CHEATZ").font(.system(size: 13, weight: .bold, design: .rounded)).tracking(3).foregroundStyle(.white)
            }
            Spacer()
            Text("iOS").font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.cyan.opacity(0.14)).foregroundStyle(.cyan).clipShape(Capsule())
        }
        .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 20)
    }

    private var filesPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("FILE LIBRARY").font(.caption.bold()).tracking(2).foregroundStyle(.gray)
            TextField("Search files", text: $searchText)
                .padding(14).background(Color.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(spacing: 12) {
                ForEach(items.filter { searchText.isEmpty || $0.title.localizedCaseInsensitiveContains(searchText) }) { item in
                    HStack(spacing: 14) {
                        Image(systemName: "doc.zipper").font(.title2).foregroundStyle(.cyan)
                            .frame(width: 46, height: 46).background(Color.cyan.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.title).font(.headline).foregroundStyle(.white)
                            Text(item.detail).font(.caption).foregroundStyle(.gray)
                            Text("Version \(item.version)").font(.caption2).foregroundStyle(.cyan)
                        }
                        Spacer()
                        Text("OFF").font(.caption2.bold()).padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color.gray.opacity(0.2)).foregroundStyle(.gray).clipShape(Capsule())
                    }
                    .padding(14).background(Color.white.opacity(0.055)).clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            Spacer()
            Text("Files become available when enabled by the administrator.")
                .font(.footnote).foregroundStyle(.gray).padding(.bottom, 12)
        }
        .padding(.horizontal, 20).padding(.top, 10)
    }

    private var accountPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("ACCOUNT").font(.caption.bold()).tracking(2).foregroundStyle(.gray)
            Text("SEER CHEATZ").font(.title2.bold()).foregroundStyle(.white)
            Text("License and account services will be connected to a secure server in the next setup stage.")
                .font(.body).foregroundStyle(.gray)
            Spacer()
        }
        .padding(22).padding(.top, 10)
    }

    private var bottomBar: some View {
        HStack {
            tabButton("square.grid.2x2.fill", title: "Files", index: 0)
            Spacer()
            tabButton("person.crop.circle", title: "Account", index: 1)
        }
        .padding(.horizontal, 42).padding(.vertical, 16)
        .background(Color.black.opacity(0.35))
    }

    private func tabButton(_ icon: String, title: String, index: Int) -> some View {
        Button { selectedTab = index } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold))
                Text(title).font(.caption2.bold())
            }
            .foregroundStyle(selectedTab == index ? Color.cyan : Color.gray)
        }
    }
}

private struct AppFile: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let version: String
    let enabled: Bool
}
