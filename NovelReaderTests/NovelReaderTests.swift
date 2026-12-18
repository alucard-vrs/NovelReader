
import XCTest
@testable import NovelReader

final class NovelReaderTests: XCTestCase {

    func testAcceptsTrustedHTTPSURLs() throws {
        let urls = [
            "https://wtr-lab.com/chapter/123",
            "https://api.wtr-lab.com/content",
            "https://cdn.wtr-lab.com/chapter.json"
        ]

        for value in urls {
            let url = try WTRLabURLSecurity.validatedContentURL(from: value)
            XCTAssertTrue(WTRLabURLSecurity.isTrustedURL(url), "Rejected: \(value)")
        }
    }

    func testAcceptsRelativeContentURLs() throws {
        let url = try WTRLabURLSecurity.validatedContentURL(
            from: "/api/chapter/content"
        )

        XCTAssertEqual(url.absoluteString, "https://wtr-lab.com/api/chapter/content")
    }

    func testRejectsHTTPURLs() {
        XCTAssertThrowsError(
            try WTRLabURLSecurity.validatedContentURL(
                from: "http://wtr-lab.com/chapter/123"
            )
        )
    }

    func testRejectsExternalDomains() {
        let urls = [
            "https://example.com/content",
            "https://wtr-lab.com.example.com/content",
            "https://fake-wtr-lab.com/content"
        ]

        for value in urls {
            XCTAssertThrowsError(
                try WTRLabURLSecurity.validatedContentURL(from: value),
                "Unexpectedly accepted: \(value)"
            )
        }
    }

    func testRejectsCredentialBearingURLs() {
        let urls = [
            "https://user@wtr-lab.com/content",
            "https://user:password@wtr-lab.com/content",
            "https://wtr-lab.com@evil.com/content"
        ]

        for value in urls {
            XCTAssertThrowsError(
                try WTRLabURLSecurity.validatedContentURL(from: value),
                "Unexpectedly accepted: \(value)"
            )
        }
    }

    func testRejectsNonStandardPorts() {
        XCTAssertThrowsError(
            try WTRLabURLSecurity.validatedContentURL(
                from: "https://wtr-lab.com:8443/content"
            )
        )
    }

    func testRedirectAcceptsTrustedDomains() throws {
        let urls = [
            "https://wtr-lab.com/content",
            "https://cdn.wtr-lab.com/content"
        ]

        for value in urls {
            let url = try XCTUnwrap(URL(string: value))
            XCTAssertTrue(WTRLabURLSecurity.isTrustedURL(url))
        }
    }

    func testRedirectRejectsUntrustedDomains() throws {
        let urls = [
            "http://wtr-lab.com/content",
            "https://example.com/content",
            "https://wtr-lab.com.example.com/content",
            "https://wtr-lab.com:8443/content",
            "https://user:password@wtr-lab.com/content"
        ]

        for value in urls {
            let url = try XCTUnwrap(URL(string: value))
            XCTAssertFalse(WTRLabURLSecurity.isTrustedURL(url))
        }
    }
}
