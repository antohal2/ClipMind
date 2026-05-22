import Foundation
import os

/// Errors returned by the LM Studio API client.
public enum LMStudioError: LocalizedError, Equatable {
    case notReachable(underlying: String)
    case modelNotFound(String)
    case httpError(status: Int, body: String)
    case decodingFailed(String)
    case emptyResponse
    case cancelled

    /// A user-readable description of the failure.
    public var errorDescription: String? {
        switch self {
        case .notReachable(let underlying):
            return "LM Studio is not reachable. \(underlying)"
        case .modelNotFound(let model):
            return "LM Studio could not find the model '\(model)'."
        case .httpError(let status, let body):
            return "LM Studio returned HTTP \(status). \(body)"
        case .decodingFailed(let message):
            return "Failed to read the LM Studio response. \(message)"
        case .emptyResponse:
            return "LM Studio returned an empty response."
        case .cancelled:
            return "The LM Studio request was cancelled."
        }
    }
}

/// An OpenAI-compatible chat completion request for LM Studio.
struct ChatCompletionRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double
    let stream: Bool
    let max_tokens: Int?
}

/// A single chat completion choice returned by LM Studio.
struct ChatCompletionChoice: Decodable {
    let message: ChatMessage
    let finish_reason: String?
}

/// The OpenAI-compatible chat completion response returned by LM Studio.
struct ChatCompletionResponse: Decodable {
    let choices: [ChatCompletionChoice]
}

/// The OpenAI-compatible model list response returned by LM Studio.
struct ModelListResponse: Decodable {
    struct Item: Decodable {
        let id: String
    }

    let data: [Item]
}

/// A lightweight OpenAI-compatible HTTP client for local LM Studio.
///
/// `baseURLProvider` and `timeoutProvider` are called per-request so that
/// Settings changes take effect without restarting the app.
actor LMStudioClient {
    private let baseURLProvider: @Sendable () -> URL
    private let timeoutProvider: @Sendable () -> TimeInterval
    private let session: URLSession
    private let logger = Logger(subsystem: "com.clipmind.app", category: "LMStudioClient")

    init(
        baseURLProvider: @Sendable @escaping () -> URL = { URL(string: "http://localhost:1234/v1")! },
        timeoutProvider: @Sendable @escaping () -> TimeInterval = { 60 },
        session: URLSession = .clipMindDefault
    ) {
        self.baseURLProvider = baseURLProvider
        self.timeoutProvider = timeoutProvider
        self.session = session
    }

    /// Fetches available model identifiers from LM Studio.
    func listModels() async throws -> [String] {
        let url = baseURLProvider().appendingPathComponent("models")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = timeoutProvider()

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
        let url = baseURLProvider().appendingPathComponent("chat/completions")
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

        logger.debug("POST \(url.absoluteString, privacy: .public)")

        do {
            let (data, response) = try await session.data(for: request)
            try validateHTTPResponse(data: data, response: response, model: model)
            let decoded = try decode(ChatCompletionResponse.self, from: data)
            let content = decoded.choices.first?.message.content.trimmingCharacters(in: .whitespacesAndNewlines)

            guard let content, !content.isEmpty else {
                throw LMStudioError.emptyResponse
            }

            return content
        } catch {
            throw mapError(error)
        }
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
                throw LMStudioError.modelNotFound(model)
            }

            throw LMStudioError.httpError(status: httpResponse.statusCode, body: body)
        }
    }

    private func decode<Response: Decodable>(_ type: Response.Type, from data: Data) throws -> Response {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw LMStudioError.decodingFailed(error.localizedDescription)
        }
    }

    private func mapError(_ error: Error) -> Error {
        if let lmStudioError = error as? LMStudioError {
            return lmStudioError
        }

        if Task.isCancelled {
            return LMStudioError.cancelled
        }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotConnectToHost, .notConnectedToInternet, .timedOut, .cancelled:
                if urlError.code == .cancelled {
                    return LMStudioError.cancelled
                }
                return LMStudioError.notReachable(underlying: urlError.localizedDescription)
            default:
                break
            }
        }

        return error
    }
}

extension URLSession {
    /// The default URLSession used by ClipMind for LM Studio requests.
    static let clipMindDefault: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 120
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()
}
