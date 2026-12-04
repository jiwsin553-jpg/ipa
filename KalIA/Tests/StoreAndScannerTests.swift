import Foundation
import XCTest
@testable import KalIA

final class StoreAndScannerTests: XCTestCase {
    @MainActor
    func testSQLitePersistenceAndBackupRoundTrip() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sqlite = root.appendingPathComponent("test.sqlite")
        let photo = Data([1, 2, 3])
        var data = AppData()
        data.profile = UserProfile(name: "Perfil de teste")
        data.progress = [BodyRecord(date: .now, weight: 70, photo: photo)]
        let first = try LocalStore(url: sqlite)
        try first.save(data)
        let saved = try LocalStore(url: sqlite).load()
        XCTAssertEqual(saved.profile?.name, data.profile?.name)
        let backup = try JSONEncoder().encode(saved)
        XCTAssertEqual(try LocalStore.decode(backup).progress.first?.photo, photo)
        data.version = 2
        XCTAssertThrowsError(try first.save(data))
        XCTAssertEqual(try first.load().profile?.name, "Perfil de teste")
    }

    func testCSVAndFormulaEscaping() throws {
        var data = AppData()
        let item = try XCTUnwrap(MealEntry(food: FoodItem(name: "=1+2", nutrients: Nutrients(kcal: 50)),
                                           amount: 100, unit: "g"))
        data.meals = [Meal(name: "Almoço", date: .now, entries: [item])]
        XCTAssertTrue(data.csv().contains("\"'=1+2\""))
        XCTAssertTrue(data.csv().contains("\"Almoço\""))
    }

    func testBarcodeValidationAndLabelColumns() {
        XCTAssertEqual(Barcode.normalized("3274080005003"), "3274080005003")
        XCTAssertNil(Barcode.normalized("3274080005004"))
        XCTAssertTrue(Barcode.matches("001234567890", "1234567890"))
        let reading = LabelReading(lines: ["Porção: 30 g", "Valor energético (kcal) 400 120 6%",
                                           "Proteínas (g) 10 3 6%", "Sódio (mg) 200 60 3%"])
        XCTAssertEqual(reading.suggestedPortion, 30)
        XCTAssertEqual(reading.nutrients(column: 0)?.kcal, 400)
        XCTAssertEqual(reading.nutrients(column: 1)?.protein, 3)
        XCTAssertNil(reading.nutrients(column: 2))
        XCTAssertNil(reading.nutrients(column: 1)?.fiber)
    }

    func testQuietHoursSuppressAlerts() throws {
        var settings = Preferences()
        settings.silent = true
        settings.silentStart = 22 * 60
        settings.silentEnd = 7 * 60
        let overnight = Reminder(title: "Teste", enabled: true, minute: 6 * 60)
        let morning = Reminder(title: "Teste", enabled: true, minute: 8 * 60)
        XCTAssertNil(ReminderService.request(for: overnight, settings: settings))
        XCTAssertNotNil(ReminderService.request(for: morning, settings: settings))
    }

    func testNetworkErrorAndMissingProduct() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OfflineProtocol.self]
        let service = OpenFoodFacts(session: URLSession(configuration: config))
        do {
            _ = try await service.product("3274080005003")
            XCTFail("Era esperada uma falha de rede.")
        } catch {
            XCTAssertEqual(error as? BarcodeError, .unavailable)
        }
        let notFound = URLSessionConfiguration.ephemeral
        notFound.protocolClasses = [NotFoundProtocol.self]
        do {
            _ = try await OpenFoodFacts(session: URLSession(configuration: notFound)).product("3274080005003")
            XCTFail("Era esperado um produto ausente.")
        } catch {
            XCTAssertEqual(error as? BarcodeError, .notFound)
        }
    }
}

private class OfflineProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

private final class NotFoundProtocol: OfflineProtocol {
    override func startLoading() {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1", headerFields: nil) else {
            super.startLoading()
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
}
