import SwiftUI

// MARK: - CONFIGURATION

enum SupabaseConfig {
    static let url = "https://ooptdxwvugzwasyanmue.supabase.co"
    static let key = "sb_publishable_6GrYaduyzLXpb9b4P7KX2Q_TOFMD903"
}

// MARK: - FILE MODEL

struct AppFile: Identifiable, Decodable {
    let id: UUID
    let title: String
    let version: String
    let storage_path: String
    let enabled: Bool
}

// MARK: - SUPABASE SERVICE

final class SupabaseService: ObservableObject {

    @Published var files: [AppFile] = []
    @Published var isLoading = false
    @Published var errorMessage = ""

    private var accessToken = ""

    func login(email: String, password: String,
               completion: @escaping (Bool) -> Void) {

        guard let url = URL(string:
            "\(SupabaseConfig.url)/auth/v1/token?grant_type=password"
        ) else {
            completion(false)
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(SupabaseConfig.key, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "email": email,
            "password": password
        ])

        isLoading = true

        URLSession.shared.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                self.isLoading = false

                guard let data = data,
                      let result = try? JSONSerialization.jsonObject(
                        with: data
                      ) as? [String: Any],
                      let token = result["access_token"] as? String else {
                    self.errorMessage = "Login failed. Check your email and password."
                    completion(false)
                    return
                }

                self.accessToken = token
                self.errorMessage = ""
                completion(true)
            }
        }.resume()
    }

    func loadFiles() {
        guard let url = URL(string:
            "\(SupabaseConfig.url)/rest/v1/app_files?select=*&enabled=eq.true&order=created_at.desc"
        ) else { return }

        var request = URLRequest(url: url)
        request.setValue(SupabaseConfig.key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        isLoading = true

        URLSession.shared.dataTask(with: request) { data, _, error in
            DispatchQueue.main.async {
                self.isLoading = false

                guard let data = data,
                      let result = try? JSONDecoder().decode(
                        [AppFile].self,
                        from: data
                      ) else {
                    self.errorMessage = "Unable to load files."
                    return
                }

                self.files = result
                self.errorMessage = "\(result.count) files available"
            }
        }.resume()
    }

    func download(_ file: AppFile,
                  completion: @escaping (URL?) -> Void) {

        let encodedPath = file.storage_path
            .split(separator: "/")
            .map {
                String($0).addingPercentEncoding(
                    withAllowedCharacters: .urlPathAllowed
                ) ?? String($0)
            }
            .joined(separator: "/")

        guard let url = URL(string:
            "\(SupabaseConfig.url)/storage/v1/object/app-files/\(encodedPath)"
        ) else {
            completion(nil)
            return
        }

        var request = URLRequest(url: url)
        request.setValue(SupabaseConfig.key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        URLSession.shared.downloadTask(with: request) {
            tempURL, response, error in

            guard let tempURL = tempURL,
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                DispatchQueue.main.async {
                    completion(nil)
                }
                return
            }

            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(
                    URL(fileURLWithPath: file.storage_path).lastPathComponent
                )

            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }

                try FileManager.default.copyItem(
                    at: tempURL,
                    to: destination
                )

                DispatchQueue.main.async {
                    completion(destination)
                }
            } catch {
                DispatchQueue.main.async {
                    completion(nil)
                }
            }
        }.resume()
    }

    func logout() {
        accessToken = ""
        files = []
        errorMessage = ""
    }
}

// MARK: - MAIN VIEW

struct ContentView: View {

    @StateObject private var service = SupabaseService()

    @State private var email = ""
    @State private var password = ""
    @State private var loggedIn = false
    @State private var selectedFile: URL?

    var body: some View {

        NavigationStack {

            ZStack {

                Color.black.ignoresSafeArea()

                VStack(spacing: 22) {

                    VStack(spacing: 6) {
                        Text("SEER CHEATZ")
                            .font(.system(size: 32, weight: .black))
                            .foregroundColor(.cyan)

                        Text("PREMIUM FILE SYSTEM")
                            .font(.caption)
                            .tracking(3)
                            .foregroundColor(.gray)
                    }

                    if !loggedIn {
                        loginView
                    } else {
                        dashboardView
                    }

                    if service.isLoading {
                        ProgressView()
                            .tint(.cyan)
                    }

                    Text(service.errorMessage)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
            .preferredColorScheme(.dark)
            .sheet(item: Binding(
                get: {
                    selectedFile.map { DownloadedFile(url: $0) }
                },
                set: {
                    selectedFile = $0?.url
                }
            )) { item in
                ShareLink(item: item.url) {
                    Label("Save or Share File",
                          systemImage: "square.and.arrow.up")
                        .padding()
                }
            }
        }
    }

    // MARK: LOGIN VIEW

    private var loginView: some View {

        VStack(spacing: 15) {

            TextField("Email Address", text: $email)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .padding()
                .background(Color.white.opacity(0.08))
                .cornerRadius(12)

            SecureField("Password", text: $password)
                .padding()
                .background(Color.white.opacity(0.08))
                .cornerRadius(12)

            Button {
                service.login(email: email, password: password) {
                    success in

                    if success {
                        loggedIn = true
                        service.loadFiles()
                    }
                }
            } label: {
                Text("LOGIN")
                    .fontWeight(.bold)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.cyan)
                    .foregroundColor(.black)
                    .cornerRadius(12)
            }
        }
    }

    // MARK: DASHBOARD

    private var dashboardView: some View {

        VStack(spacing: 16) {

            HStack {
                Text("AVAILABLE FILES")
                    .fontWeight(.bold)
                    .foregroundColor(.white)

                Spacer()

                Button("REFRESH") {
                    service.loadFiles()
                }
                .foregroundColor(.cyan)
            }

            ScrollView {
                LazyVStack(spacing: 12) {

                    ForEach(service.files) { file in

                        VStack(alignment: .leading, spacing: 12) {

                            HStack {
                                Text(file.title)
                                    .font(.headline)
                                    .foregroundColor(.white)

                                Spacer()

                                Text("v\(file.version)")
                                    .font(.caption)
                                    .foregroundColor(.cyan)
                            }

                            Button {
                                service.download(file) { url in
                                    if let url = url {
                                        selectedFile = url
                                    } else {
                                        service.errorMessage = "Download failed"
                                    }
                                }
                            } label: {
                                Label("DOWNLOAD",
                                      systemImage: "arrow.down.circle")
                                    .fontWeight(.bold)
                                    .frame(maxWidth: .infinity)
                                    .padding()
                                    .background(Color.cyan)
                                    .foregroundColor(.black)
                                    .cornerRadius(10)
                            }
                        }
                        .padding()
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(15)
                    }
                }
            }

            Button("LOGOUT") {
                service.logout()
                loggedIn = false
                password = ""
            }
            .foregroundColor(.red)
        }
    }
}

struct DownloadedFile: Identifiable {
    let id = UUID()
    let url: URL
}
