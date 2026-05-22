import Foundation
import XCTest
@testable import ClipMind

final class LMStudioClientTests: XCTestCase {
    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        MockURLProtocol.startHandler = nil
        MockURLProtocol.stopHandler = nil
        super.tearDown()
    }

    func test_listModels_success_returnsModelIds() async throws {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.path, "/v1/models")
            return try Self.response(
                statusCode: 200,
                body: #"{"data":[{"id":"b-model"},{"id":"a-model"},{"id":"a-model"}]}"#,
                request: request
            )
        }

        let models = try await client.listModels()

        XCTAssertEqual(models, ["a-model", "b-model"])
    }

    func test_listModels_emptyData_returnsEmptyArray() async throws {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            try Self.response(statusCode: 200, body: #"{"data":[]}"#, request: request)
        }

        let models = try await client.listModels()

        XCTAssertEqual(models, [])
    }

    func test_complete_success_returnsTrimmedContent() async throws {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            try Self.response(
                statusCode: 200,
                body: #"{"choices":[{"message":{"role":"assistant","content":"  Hello there\n"},"finish_reason":"stop"}]}"#,
                request: request
            )
        }

        let content = try await client.complete(
            model: "test-model",
            systemPrompt: "Be brief.",
            userMessage: "Hi",
            temperature: 0.2
        )

        XCTAssertEqual(content, "Hello there")
    }

    func test_complete_emptyContent_throwsEmptyResponse() async {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            try Self.response(
                statusCode: 200,
                body: #"{"choices":[{"message":{"role":"assistant","content":" \n\t "},"finish_reason":"stop"}]}"#,
                request: request
            )
        }

        await assertThrowsLMStudioError(.emptyResponse) {
            _ = try await client.complete(
                model: "test-model",
                systemPrompt: "Prompt",
                userMessage: "Message",
                temperature: 0.1
            )
        }
    }

    func test_complete_404WithModelInBody_throwsModelNotFound() async {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            try Self.response(
                statusCode: 404,
                body: #"{"error":"model was not found"}"#,
                request: request
            )
        }

        await assertThrowsLMStudioError(.modelNotFound("missing-model")) {
            _ = try await client.complete(
                model: "missing-model",
                systemPrompt: "Prompt",
                userMessage: "Message",
                temperature: 0.1
            )
        }
    }

    func test_complete_500_throwsHttpError() async {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            try Self.response(statusCode: 500, body: "server failed", request: request)
        }

        await assertThrowsLMStudioError(.httpError(status: 500, body: "server failed")) {
            _ = try await client.complete(
                model: "test-model",
                systemPrompt: "Prompt",
                userMessage: "Message",
                temperature: 0.1
            )
        }
    }

    func test_complete_malformedJSON_throwsDecodingFailed() async {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            try Self.response(statusCode: 200, body: #"{"choices":["#, request: request)
        }

        do {
            _ = try await client.complete(
                model: "test-model",
                systemPrompt: "Prompt",
                userMessage: "Message",
                temperature: 0.1
            )
            XCTFail("Expected decodingFailed")
        } catch let error as LMStudioError {
            guard case .decodingFailed(let message) = error else {
                return XCTFail("Expected decodingFailed, got \(error)")
            }
            XCTAssertFalse(message.isEmpty)
        } catch {
            XCTFail("Expected LMStudioError, got \(error)")
        }
    }

    func test_complete_connectionRefused_throwsNotReachable() async {
        let client = makeClient()
        let urlError = URLError(.cannotConnectToHost)
        MockURLProtocol.requestHandler = { _ in
            throw urlError
        }

        do {
            _ = try await client.complete(
                model: "test-model",
                systemPrompt: "Prompt",
                userMessage: "Message",
                temperature: 0.1
            )
            XCTFail("Expected notReachable")
        } catch let error as LMStudioError {
            XCTAssertEqual(error, .notReachable(underlying: urlError.localizedDescription))
        } catch {
            XCTFail("Expected LMStudioError, got \(error)")
        }
    }

    func test_complete_requestEncoding_hasCorrectURLAndBody() async throws {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.url?.absoluteString, "http://localhost:1234/v1/chat/completions")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")

            let body = try XCTUnwrap(Self.bodyData(from: request))
            let decoded = try JSONDecoder().decode(CapturedChatCompletionRequest.self, from: body)

            XCTAssertEqual(decoded.model, "test-model")
            XCTAssertEqual(decoded.messages, [.system("System"), .user("User")])
            XCTAssertEqual(decoded.temperature, 0.7)
            XCTAssertFalse(decoded.stream)
            XCTAssertEqual(decoded.max_tokens, 42)

            return try Self.response(
                statusCode: 200,
                body: #"{"choices":[{"message":{"role":"assistant","content":"Done"},"finish_reason":"stop"}]}"#,
                request: request
            )
        }

        let content = try await client.complete(
            model: "test-model",
            systemPrompt: "System",
            userMessage: "User",
            temperature: 0.7,
            maxTokens: 42
        )

        XCTAssertEqual(content, "Done")
    }

    func test_complete_cancellation_throwsCancelled() async {
        let client = makeClient()
        MockURLProtocol.requestHandler = { request in
            try await Task.sleep(nanoseconds: 1_000_000_000)
            return try Self.response(
                statusCode: 200,
                body: #"{"choices":[{"message":{"role":"assistant","content":"Late"},"finish_reason":"stop"}]}"#,
                request: request
            )
        }

        let task = Task {
            try await client.complete(
                model: "test-model",
                systemPrompt: "Prompt",
                userMessage: "Message",
                temperature: 0.1
            )
        }
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Expected cancelled")
        } catch let error as LMStudioError {
            XCTAssertEqual(error, .cancelled)
        } catch {
            XCTFail("Expected LMStudioError, got \(error)")
        }
    }

    func test_errorDescriptions_areUserReadable() {
        let errors: [LMStudioError] = [
            .notReachable(underlying: "Connection refused"),
            .modelNotFound("missing-model"),
            .httpError(status: 500, body: "server failed"),
            .decodingFailed("bad JSON"),
            .emptyResponse,
            .cancelled
        ]

        for error in errors {
            let description = error.errorDescription
            XCTAssertNotNil(description)
            XCTAssertFalse(description?.isEmpty ?? true)
        }
    }

    func test_clipMindDefaultSession_hasExpectedConfiguration() {
        let configuration = URLSession.clipMindDefault.configuration

        XCTAssertEqual(configuration.timeoutIntervalForRequest, 60)
        XCTAssertEqual(configuration.timeoutIntervalForResource, 120)
        XCTAssertFalse(configuration.waitsForConnectivity)
    }

    private func makeClient() -> LMStudioClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        return LMStudioClient(
            baseURLProvider: { URL(string: "http://localhost:1234/v1")! },
            timeoutProvider: { 60 },
            session: session
        )
    }

    private static func response(
        statusCode: Int,
        body: String,
        request: URLRequest
    ) throws -> (HTTPURLResponse, Data) {
        let url = try XCTUnwrap(request.url)
        let response = try XCTUnwrap(HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: nil,
            headerFields: nil
        ))
        return (response, Data(body.utf8))
    }

    private static func bodyData(from request: URLRequest) -> Data? {
        if let httpBody = request.httpBody {
            return httpBody
        }

        guard let stream = request.httpBodyStream else {
            return nil
        }

        stream.open()
        defer { stream.close() }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)

        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count < 0 {
                return nil
            }

            if count == 0 {
                break
            }

            data.append(buffer, count: count)
        }

        return data
    }

    private func assertThrowsLMStudioError(
        _ expectedError: LMStudioError,
        operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("Expected \(expectedError)")
        } catch let error as LMStudioError {
            XCTAssertEqual(error, expectedError)
        } catch {
            XCTFail("Expected LMStudioError, got \(error)")
        }
    }
}

private struct CapturedChatCompletionRequest: Decodable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double
    let stream: Bool
    let max_tokens: Int?
}

final class MockURLProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) async throws -> (HTTPURLResponse, Data))?
    static var startHandler: ((URLRequest) -> Void)?
    static var stopHandler: (() -> Void)?

    private var loadingTask: Task<Void, Never>?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.startHandler?(request)

        loadingTask = Task {
            guard let handler = Self.requestHandler else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }

            do {
                let (response, data) = try await handler(request)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }
    }

    override func stopLoading() {
        Self.stopHandler?()
        loadingTask?.cancel()
        loadingTask = nil
    }
}
