import SwiftUI
import Combine

// MARK: - CONFIGURATION

enum SupabaseConfig {
    static let url = "https://ooptdxwvugzwasyanmue.supabase.co"
    static let key = "sb_publishable_6GrYaduyzLXpb9b4P7KX2Q_TOFMD903"
}

// MARK: - MODELS

struct AppFile: Identifiable, Decodable {
    let id: UUID
    let title: String
    let version: String
    let storage_path: String
    let enabled: Bool
}

struct Wallet: Decodable {
    let balance: Double
    let currency: String
}

struct LicenseKey: Identifiable, Decodable {
    let id: UUID
    let license_key: String
    let duration_days: Int
    let price: Double
    let created_at: String
    let expires_at: String
    let status: String
}

struct KeyPrice: Identifiable, Decodable {
    var id: UUID
    let duration_days: Int
    let price: Double
    let enabled: Bool
}

struct GeneratedKey: Decodable {
    let generated_key: String
    let expiry_date: String
    let remaining_balance: Double
}

// MARK: - SUPABASE SERVICE

@MainActor
final class SupabaseService: ObservableObject {

    @Published var files: [AppFile] = []
    @Published var keys: [LicenseKey] = []
    @Published var prices: [KeyPrice] = []

    @Published var walletBalance: Double = 0
    @Published var currency = "USD"

    @Published var userRole = ""
    @Published var userID = ""

    @Published var isLoading = false
    @Published var errorMessage = ""
    @Published var successMessage = ""

    private var accessToken = ""

    // MARK: REQUEST

    private func makeRequest(
        path: String,
        method: String = "GET",
        body: Data? = nil
    ) -> URLRequest? {

        guard let url = URL(
            string: "\(SupabaseConfig.url)\(path)"
        ) else {
            return nil
        }

        var request = URLRequest(url: url)
        request.httpMethod = method

        request.setValue(
            SupabaseConfig.key,
            forHTTPHeaderField: "apikey"
        )

        request.setValue(
            "Bearer \(accessToken)",
            forHTTPHeaderField: "Authorization"
        )

        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        request.httpBody = body

        return request
    }

    private func requestData(
        path: String,
        method: String = "GET",
        body: Data? = nil
    ) async throws -> Data {

        guard let request = makeRequest(
            path: path,
            method: method,
            body: body
        ) else {
            throw URLError(.badURL)
        }

        let (data, response) =
            try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {

            let message = String(
                data: data,
                encoding: .utf8
            ) ?? "Request failed"

            throw NSError(
                domain: "Supabase",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: message
                ]
            )
        }

        return data
    }

    // MARK: LOGIN

    func login(
        email: String,
        password: String
    ) async -> Bool {

        isLoading = true
        errorMessage = ""

        defer {
            isLoading = false
        }

        do {

            let body = try JSONSerialization.data(
                withJSONObject: [
                    "email": email,
                    "password": password
                ]
            )

            let data = try await requestData(
                path: "/auth/v1/token?grant_type=password",
                method: "POST",
                body: body
            )

            let result = try JSONSerialization.jsonObject(
                with: data
            ) as? [String: Any]

            guard let token = result?["access_token"] as? String,
                  let id = (result?["user"] as? [String: Any])?["id"] as? String else {
                throw URLError(.userAuthenticationRequired)
            }

            accessToken = token
            userID = id

            return await loadUserRole()

        } catch {

            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: LOAD ROLE

    func loadUserRole() async -> Bool {

        do {

            let data = try await requestData(
                path: "/rest/v1/app_roles?select=role&user_id=eq.\(userID)"
            )

            let rows = try JSONSerialization.jsonObject(
                with: data
            ) as? [[String: Any]]

            guard let role = rows?.first?["role"] as? String,
                  ["admin", "reseller", "user"].contains(role) else {

                errorMessage = "Account role not found"
                return false
            }

            userRole = role

            return true

        } catch {

            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: LOAD FILES

    func loadFiles() async {

        do {

            let data = try await requestData(
                path: "/rest/v1/app_files?select=*&enabled=eq.true&order=created_at.desc"
            )

            files = try JSONDecoder().decode(
                [AppFile].self,
                from: data
            )

        } catch {

            errorMessage = error.localizedDescription
        }
    }

    // MARK: WALLET

    func loadWallet() async {

        do {

            let data = try await requestData(
                path: "/rest/v1/reseller_wallets?select=balance,currency&user_id=eq.\(userID)"
            )

            let result = try JSONDecoder().decode(
                [Wallet].self,
                from: data
            )

            if let wallet = result.first {
                walletBalance = wallet.balance
                currency = wallet.currency
            }

        } catch {

            errorMessage = error.localizedDescription
        }
    }

    // MARK: LOAD KEYS

    func loadKeys() async {

        do {

            let filter: String

            if userRole == "admin" {
                filter = ""
            } else if userRole == "reseller" {
                filter = "&created_by=eq.\(userID)"
            } else {
                filter = "&owner_id=eq.\(userID)"
            }

            let data = try await requestData(
                path: "/rest/v1/license_keys?select=*&order=created_at.desc\(filter)"
            )

            keys = try JSONDecoder().decode(
                [LicenseKey].self,
                from: data
            )

        } catch {

            errorMessage = error.localizedDescription
        }
    }

    // MARK: LOAD PRICES

    func loadPrices() async {

        do {

            let data = try await requestData(
                path: "/rest/v1/key_prices?select=*&order=duration_days.asc"
            )

            prices = try JSONDecoder().decode(
                [KeyPrice].self,
                from: data
            )

        } catch {

            errorMessage = error.localizedDescription
        }
    }

    // MARK: GENERATE KEY

    func generateKey(duration: Int) async {

        isLoading = true

        defer {
            isLoading = false
        }

        do {

            let body = try JSONSerialization.data(
                withJSONObject: [
                    "p_duration": duration
                ]
            )

            let data = try await requestData(
                path: "/rest/v1/rpc/generate_reseller_key",
                method: "POST",
                body: body
            )

            let result = try JSONDecoder().decode(
                [GeneratedKey].self,
                from: data
            )

            if let generated = result.first {

                successMessage =
                    "Key: \(generated.generated_key)\nExpiry: \(generated.expiry_date)"

                walletBalance = generated.remaining_balance

                await loadKeys()
            }

        } catch {

            errorMessage = error.localizedDescription
        }
    }

    // MARK: ADMIN PRICE UPDATE

    func updatePrice(
        duration: Int,
        price: Double
    ) async {

        do {

            let body = try JSONSerialization.data(
                withJSONObject: [
                    "p_duration": duration,
                    "p_price": price
                ]
            )

            _ = try await requestData(
                path: "/rest/v1/rpc/admin_set_key_price",
                method: "POST",
                body: body
            )

            successMessage = "Price Updated Successfully"

            await loadPrices()

        } catch {

            errorMessage = error.localizedDescription
        }
    }

    // MARK: ADMIN WALLET TOP UP

    func addWallet(
        userID: String,
        amount: Double
    ) async {

        do {

            let body = try JSONSerialization.data(
                withJSONObject: [
                    "p_user_id": userID,
                    "p_amount": amount
                ]
            )

            _ = try await requestData(
                path: "/rest/v1/rpc/admin_add_wallet_balance",
                method: "POST",
                body: body
            )

            successMessage = "Wallet Updated Successfully"

        } catch {

            errorMessage = error.localizedDescription
        }
    }

    // MARK: DOWNLOAD FILE

    func download(
        file: AppFile
    ) async -> URL? {

        let encodedPath = file.storage_path
            .split(separator: "/")
            .map {
                String($0).addingPercentEncoding(
                    withAllowedCharacters: .urlPathAllowed
                ) ?? String($0)
            }
            .joined(separator: "/")

        guard let url = URL(
            string: "\(SupabaseConfig.url)/storage/v1/object/app-files/\(encodedPath)"
        ) else {
            return nil
        }

        var request = URLRequest(url: url)

        request.setValue(
            SupabaseConfig.key,
            forHTTPHeaderField: "apikey"
        )

        request.setValue(
            "Bearer \(accessToken)",
            forHTTPHeaderField: "Authorization"
        )

        do {

            let (tempURL, response) =
                try await URLSession.shared.download(for: request)

            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                return nil
            }

            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent(
                    URL(fileURLWithPath: file.storage_path).lastPathComponent
                )

            if FileManager.default.fileExists(
                atPath: destination.path
            ) {
                try FileManager.default.removeItem(
                    at: destination
                )
            }

            try FileManager.default.copyItem(
                at: tempURL,
                to: destination
            )

            return destination

        } catch {

            errorMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: LOGOUT

    func logout() {

        accessToken = ""
        userID = ""
        userRole = ""

        files = []
        keys = []
        prices = []

        walletBalance = 0

        errorMessage = ""
        successMessage = ""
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

                Color.black
                    .ignoresSafeArea()

                VStack(spacing: 20) {

                    header

                    if !loggedIn {

                        loginView

                    } else {

                        switch service.userRole {

                        case "admin":
                            adminPanel

                        case "reseller":
                            resellerPanel

                        default:
                            userPanel
                        }
                    }

                    if service.isLoading {
                        ProgressView()
                            .tint(.cyan)
                    }

                    if !service.errorMessage.isEmpty {
                        Text(service.errorMessage)
                            .foregroundColor(.red)
                            .font(.caption)
                    }

                    if !service.successMessage.isEmpty {
                        Text(service.successMessage)
                            .foregroundColor(.green)
                            .font(.caption)
                            .textSelection(.enabled)
                    }

                    Spacer(minLength: 0)
                }
                .padding()
            }
            .preferredColorScheme(.dark)
            .task {
                // No automatic login.
            }
            .sheet(item: Binding(
                get: {
                    selectedFile.map {
                        DownloadedFile(url: $0)
                    }
                },
                set: {
                    selectedFile = $0?.url
                }
            )) { item in

                ShareLink(item: item.url) {
                    Label(
                        "Save or Share File",
                        systemImage: "square.and.arrow.up"
                    )
                    .padding()
                }
            }
        }
    }

    // MARK: HEADER

    private var header: some View {

        VStack(spacing: 6) {

            Text("SEER CHEATZ")
                .font(.system(size: 32, weight: .black))
                .foregroundColor(.cyan)

            Text("PREMIUM MANAGEMENT SYSTEM")
                .font(.caption)
                .tracking(2)
                .foregroundColor(.gray)
        }
        .padding(.top, 20)
    }

    // MARK: LOGIN

    private var loginView: some View {

        VStack(spacing: 16) {

            Text("ACCOUNT LOGIN")
                .font(.headline)
                .foregroundColor(.white)

            TextField("Email Address", text: $email)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .autocorrectionDisabled()
                .padding()
                .background(Color.white.opacity(0.08))
                .cornerRadius(12)

            SecureField("Password", text: $password)
                .padding()
                .background(Color.white.opacity(0.08))
                .cornerRadius(12)

            Button {

                Task {

                    let success = await service.login(
                        email: email,
                        password: password
                    )

                    if success {

                        loggedIn = true

                        await service.loadFiles()
                        await service.loadKeys()

                        if service.userRole == "admin" {
                            await service.loadPrices()
                        }

                        if service.userRole == "reseller" {
                            await service.loadWallet()
                            await service.loadPrices()
                        }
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

    // MARK: ADMIN PANEL

    private var adminPanel: some View {

        ScrollView {

            VStack(spacing: 18) {

                panelTitle("ADMIN DASHBOARD")

                // KEY PRICES

                sectionTitle("KEY PRICE MANAGEMENT")

                ForEach(service.prices) { item in

                    PriceEditor(
                        duration: item.duration_days,
                        currentPrice: item.price
                    ) { newPrice in

                        Task {
                            await service.updatePrice(
                                duration: item.duration_days,
                                price: newPrice
                            )
                        }
                    }
                }

                // WALLET TOP UP

                sectionTitle("RESELLER WALLET TOP-UP")

                AdminWalletView { id, amount in

                    Task {
                        await service.addWallet(
                            userID: id,
                            amount: amount
                        )
                    }
                }

                // ALL KEYS

                sectionTitle("ALL LICENSE KEYS")

                keyList

                refreshButton

                logoutButton
            }
        }
    }

    // MARK: RESELLER PANEL

    private var resellerPanel: some View {

        ScrollView {

            VStack(spacing: 18) {

                panelTitle("RESELLER DASHBOARD")

                VStack(spacing: 8) {

                    Text("WALLET BALANCE")
                        .font(.caption)
                        .foregroundColor(.gray)

                    Text(
                        String(
                            format: "%.2f %@",
                            service.walletBalance,
                            service.currency
                        )
                    )
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.green)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.white.opacity(0.08))
                .cornerRadius(15)

                sectionTitle("GENERATE LICENSE KEY")

                ForEach([1, 7, 30], id: \.self) { duration in

                    Button {

                        Task {
                            await service.generateKey(
                                duration: duration
                            )
                        }

                    } label: {

                        HStack {

                            Text("\(duration) DAY KEY")

                            Spacer()

                            if let price = service.prices.first(
                                where: {
                                    $0.duration_days == duration
                                }
                            ) {

                                Text(
                                    String(
                                        format: "%.2f %@",
                                        price.price,
                                        service.currency
                                    )
                                )
                            }

                            Image(systemName: "plus.circle.fill")
                        }
                        .fontWeight(.bold)
                        .padding()
                        .background(Color.cyan)
                        .foregroundColor(.black)
                        .cornerRadius(12)
                    }
                }

                sectionTitle("MY GENERATED KEYS")

                keyList

                refreshButton

                logoutButton
            }
        }
    }

    // MARK: USER PANEL

    private var userPanel: some View {

        VStack(spacing: 15) {

            panelTitle("USER DASHBOARD")

            sectionTitle("AVAILABLE FILES")

            ScrollView {

                LazyVStack(spacing: 12) {

                    ForEach(service.files) { file in

                        VStack(alignment: .leading, spacing: 12) {

                            HStack {

                                Text(file.title)
                                    .font(.headline)

                                Spacer()

                                Text("v\(file.version)")
                                    .foregroundColor(.cyan)
                            }

                            Button {

                                Task {

                                    if let url = await service.download(
                                        file: file
                                    ) {
                                        selectedFile = url
                                    } else {
                                        service.errorMessage =
                                            "Download failed"
                                    }
                                }

                            } label: {

                                Label(
                                    "DOWNLOAD",
                                    systemImage: "arrow.down.circle"
                                )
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

            logoutButton
        }
    }

    // MARK: KEY LIST

    private var keyList: some View {

        LazyVStack(spacing: 10) {

            ForEach(service.keys) { key in

                VStack(alignment: .leading, spacing: 8) {

                    Text(key.license_key)
                        .font(.system(.headline, design: .monospaced))
                        .foregroundColor(.cyan)
                        .textSelection(.enabled)

                    HStack {

                        Text("\(key.duration_days) Days")

                        Spacer()

                        Text(key.status.uppercased())
                            .foregroundColor(
                                key.status == "active"
                                ? .green : .red
                            )
                    }
                    .font(.caption)

                    Text("Expiry: \(key.expires_at)")
                        .font(.caption2)
                        .foregroundColor(.gray)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.08))
                .cornerRadius(12)
            }
        }
    }

    // MARK: COMPONENTS

    private func panelTitle(_ title: String) -> some View {

        Text(title)
            .font(.title2.bold())
            .foregroundColor(.cyan)
            .frame(maxWidth: .infinity)
    }

    private func sectionTitle(_ title: String) -> some View {

        Text(title)
            .font(.headline)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var refreshButton: some View {

        Button("REFRESH DATA") {

            Task {

                await service.loadKeys()
                await service.loadFiles()

                if service.userRole == "admin" {
                    await service.loadPrices()
                }

                if service.userRole == "reseller" {
                    await service.loadWallet()
                    await service.loadPrices()
                }
            }
        }
        .foregroundColor(.cyan)
    }

    private var logoutButton: some View {

        Button("LOGOUT") {

            service.logout()

            loggedIn = false
            email = ""
            password = ""
        }
        .foregroundColor(.red)
        .padding()
    }
}

// MARK: - PRICE EDITOR

struct PriceEditor: View {

    let duration: Int
    let currentPrice: Double
    let onSave: (Double) -> Void

    @State private var price = ""

    var body: some View {

        VStack(alignment: .leading, spacing: 10) {

            Text("\(duration) Days Key")
                .fontWeight(.bold)

            TextField(
                "Enter Price",
                text: $price
            )
            .keyboardType(.decimalPad)
            .padding()
            .background(Color.white.opacity(0.08))
            .cornerRadius(10)

            Button("UPDATE PRICE") {

                if let value = Double(price),
                   value >= 0 {

                    onSave(value)
                }
            }
            .foregroundColor(.cyan)
        }
        .padding()
        .background(Color.white.opacity(0.08))
        .cornerRadius(12)
        .onAppear {
            price = String(currentPrice)
        }
    }
}

// MARK: - ADMIN WALLET

struct AdminWalletView: View {

    let onTopUp: (String, Double) -> Void

    @State private var resellerID = ""
    @State private var amount = ""

    var body: some View {

        VStack(spacing: 12) {

            TextField(
                "Reseller User UUID",
                text: $resellerID
            )
            .textInputAutocapitalization(.never)
            .padding()
            .background(Color.white.opacity(0.08))
            .cornerRadius(10)

            TextField(
                "Amount",
                text: $amount
            )
            .keyboardType(.decimalPad)
            .padding()
            .background(Color.white.opacity(0.08))
            .cornerRadius(10)

            Button("ADD WALLET BALANCE") {

                guard !resellerID.isEmpty,
                      let value = Double(amount),
                      value > 0 else {
                    return
                }

                onTopUp(resellerID, value)
            }
            .fontWeight(.bold)
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color.green)
            .foregroundColor(.black)
            .cornerRadius(10)
        }
    }
}

// MARK: - DOWNLOAD MODEL

struct DownloadedFile: Identifiable {

    let id = UUID()
    let url: URL
}
