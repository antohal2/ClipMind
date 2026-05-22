import Foundation

/// Represents the state of a provider connection test.
enum TestStatus: Equatable {
    case idle
    case testing
    case success(Int)
    case failure(String)
}
