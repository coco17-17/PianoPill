import Combine

@MainActor
final class Diagnostics: ObservableObject {
    @Published private(set) var canPost = false
    @Published private(set) var axTrusted = false
    @Published var instruction: String?

    func checkPermissions() {
        canPost = Permissions.canPost
        axTrusted = Permissions.axTrusted
        if canPost && axTrusted { instruction = nil }
    }
}
