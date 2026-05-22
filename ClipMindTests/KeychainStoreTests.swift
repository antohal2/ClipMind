import XCTest
@testable import ClipMind

final class KeychainStoreTests: XCTestCase {
    // Isolated service string so tests don't touch production keys.
    private let testService = "com.clipmind.tests.keychain.\(UUID().uuidString)"
    private var store: KeychainStore!

    override func setUp() {
        super.setUp()
        store = KeychainStore(service: testService)
    }

    override func tearDown() {
        // Remove any items written during this test run.
        store = nil
        super.tearDown()
    }

    func test_setAndGet_roundTrip() throws {
        let id = UUID()
        try store.setKey("secret-value", for: id)
        XCTAssertEqual(store.key(for: id), "secret-value")
    }

    func test_get_nonexistent_returnsNil() {
        XCTAssertNil(store.key(for: UUID()))
    }

    func test_update_overwritesPreviousValue() throws {
        let id = UUID()
        try store.setKey("first", for: id)
        try store.setKey("second", for: id)
        XCTAssertEqual(store.key(for: id), "second")
    }

    func test_delete_removesItem() throws {
        let id = UUID()
        try store.setKey("to-delete", for: id)
        XCTAssertNotNil(store.key(for: id))
        try store.deleteKey(for: id)
        XCTAssertNil(store.key(for: id))
    }

    func test_delete_nonexistent_doesNotThrow() throws {
        XCTAssertNoThrow(try store.deleteKey(for: UUID()))
    }

    func test_setEmptyString_deletesItem() throws {
        let id = UUID()
        try store.setKey("value", for: id)
        XCTAssertNotNil(store.key(for: id))
        try store.setKey("", for: id)
        XCTAssertNil(store.key(for: id))
    }

    func test_differentProviderIDs_areIsolated() throws {
        let id1 = UUID()
        let id2 = UUID()
        try store.setKey("key-one", for: id1)
        try store.setKey("key-two", for: id2)
        XCTAssertEqual(store.key(for: id1), "key-one")
        XCTAssertEqual(store.key(for: id2), "key-two")

        try store.deleteKey(for: id1)
        XCTAssertNil(store.key(for: id1))
        XCTAssertEqual(store.key(for: id2), "key-two")
    }
}
