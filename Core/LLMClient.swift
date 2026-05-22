import Foundation
import os

/// Errors returned by the LLM API client.
public enum LLMError: LocalizedError, Equatable {
    case notReachable(underlying: String)
    case modelNotFound(String)
    case httpError(status: Int, body: String)
    case decodingFailed(String)
    case emptyResponse
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .notReachable(let underlying):
            return "Cannot reach the LLM provider. \(underlying)"
        case .modelNotFound(let model):
            return "The LLM provider could not find the model '\(model)'."
        case .httpError(let status, let body):
            return "The LLM provider returned HTTP \(status). \(body)"
        case .decodingFailed(let message):
            return "Failed to read the LLM provider response. \(message)"
        case .emptyResponse:
            return "The LLM provider returned an empty response."
        case .cancelled:
            return "The request was cancelled."
        }
    }
}

/// An OpenAI-compatible chat completion request.
struct ChatCompletionRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double
    let stream: Bool
    let max_tokens: Int?
}

/// A single chat completion choice returned by the provider.
struct ChatCompletionChoice: Decodable {
    let message: ChatMessage
    let finish_reason: String?
}

/// The OpenAI-compatible chat completion response.
struct ChatCompletionResponse: Decodable {
    let choices: [ChatCompletionChoice]
}

/// The OpenAI-compatible model list response.
struct ModelListResponse: Decodable {
    struct Item: Decodable {
        let id: String
    }

    let data: [Item]
}

/// A lightweight OpenAI-compatible HTTP client that supports multiple providers.
///
/// Closures are called per-request so that provider switches and settings changes
/// take effect without restarting the app.
actor LLMClient {
    private let providerProvider: @Sendable () -> Provider
    private let apiKeyProvider: @Sendable (UUID) -> String?
    private let timeoutProvider: @Sendable () -> TimeInterval
    private let session: URLSession
    private let logger = Logger(subsystem: "com.clipmind.app", category: "LLMClient")

    init(
        providerProvider: @Sendable @escaping () -> Provider,
        apiKeyProvider: @Sendable @escaping (UUID) -> String?,
        timeoutProvider: @Sendable @escaping () -> TimeInterval,
        session: URLSession = .clipMindDefault
    ) {
        self.providerProvider = providerProvider
        self.apiKeyProvider = apiKeyProvider
        self.timeoutProvider = timeoutProvider
        self.session = session
    }

    /// Fetches available model identifiers from the active provider.
    func listModels() async throws -> [String] {
        let provider = providerProvider()
        guard let baseURL = URL(string: provider.baseURL) else {
            throw LLMError.notReachable(underlying: "Invalid base URL: \(provider.baseURL)")
        }
        let url = baseURL.appendingPathComponent("models")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = timeoutProvider()
        applyAuth(to: &request, providerID: provider.id)

        logger.debug("GET \(url.absoluteString, privacy: .public)")

        do {
            let (data, response) = try await session.data(for: request)
            try validateHTTPResponse(data: data, response: response, model: nil)
            let decoded = try decode(ModelListResponse.self, from: data)
            return Array(Set(decoded.data.map(\.id))).sorted()
        } catch {
            throw mapError(error)
        }
    }

    /// Sends a non-streaming chat completion request and returns trimmed assistant content.
    func complete(
        model: String,
        systemPrompt: String,
        userMessage: String,
        temperature: Double,
        maxTokens: Int? = nil
    ) async throws -> String {
        let provider = providerProvider()
        guard let baseURL = URL(string: provider.baseURL) else {
            throw LLMError.notReachable(underlying: "Invalid base URL: \(provider.baseURL)")
        }
        let url = baseURL.appendingPathComponent("chat/completions")
        let completionRequest = ChatCompletionRequest(
            model: model,
            messages: [
                .system(systemPrompt),
                .user(userMessage)
            ],
            temperature: temperature,
            stream: false,
            max_tokens: maxTokens
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(completionRequest)
        request.timeoutInterval = timeoutProvider()
        applyAuth(to: &request, providerID: provider.id)

        logger.debug("POST \(url.absoluteString, privacy: .public)")

        do {
            let (data, response) = try await session.data(for: request)
            try validateHTTPResponse(data: data, response: response, model: model)
            let decoded = try decode(ChatCompletionResponse.self, from: data)
            let content = decoded.choices.first?.message.content.trimmingCharacters(in: .whitespacesAndNewlines)

            guard let content, !content.isEmpty else {
                throw LLMError.emptyResponse
            }

            return content
        } catch {
            throw mapError(error)
        }
    }

    // MARK: - Private

    private func applyAuth(to request: inout URLRequest, providerID: UUID) {
        guard let key = apiKeyProvider(providerID), !key.isEmpty else { return }
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    }

    private func validateHTTPResponse(data: Data, response: URLResponse, model: String?) throws {
        guard let httpResponse = response as? HTTPURLResponse else {
            return
        }

        logger.debug(
            "Response status=\(httpResponse.statusCode, privacy: .public) bytes=\(data.count, privacy: .public)"
        )

        guard (200..<300).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""

            if httpResponse.statusCode == 404,
               let model,
               body.localizedCaseInsensitiveContains("model") {
                throw LLMError.modelNotFound(model)
            }

            throw LLMError.httpError(status: httpResponse.statusCode, body: body)
        }
    }

    private func decode<Response: Decodable>(_ type: Response.Type, from data: Data) throws -> Response {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw LLMError.decodingFailed(error.localizedDescription)
        }
    }

    private func mapError(_ error: Error) -> Error {
        if let llmError = error as? LLMError {
            return llmError
        }

        if Task.isCancelled {
            return LLMError.cancelled
        }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotConnectToHost, .notConnectedToInternet, .timedOut, .cancelled:
                if urlError.code == .cancelled {
                    return LLMError.cancelled
                }
                return LLMError.notReachable(underlying: urlError.localizedDescription)
            default:
                break
            }
        }

        return error
    }
}

extension URLSession {
    /// The default URLSession used by ClipMind for LLM requests.
    static let clipMindDefault: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 120
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()
}
