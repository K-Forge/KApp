import XCTest
@testable import KApp

/// The fake OIDC server's flow: authorization code with PKCE, and a redirect checked by its state.
final class OIDCSignInTests: XCTestCase {

    func testTheChallengeIsTheUnpaddedBase64URLOfSHA256() {
        // SHA-256 of "abc" is the FIPS 180-2 example ba7816bf…15ad; here in base64url, unpadded.
        XCTAssertEqual(PKCE.challenge("abc"), "ungWv48Bz-pBQUDeXa4iI7ADYaOWF3qctBD_YfIAFa0")
    }

    func testVerifiersAreLongEnoughAndNeverRepeat() {
        let first = PKCE.verifier()
        XCTAssertEqual(first.count, 43)
        XCTAssertNotEqual(first, PKCE.verifier())
        XCTAssertNil(first.rangeOfCharacter(from: CharacterSet(charactersIn: "+/=")))
    }

    @MainActor
    func testTheAuthorizeURLAsksForACodeWithS256() throws {
        let url = OIDCSignIn.authorizeURL(
            URL(string: "http://localhost:8090/kapp/authorize")!, state: "s1", verifier: "v"
        )
        let items = Dictionary(uniqueKeysWithValues:
            (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(items["response_type"], "code")
        XCTAssertEqual(items["client_id"], "kapp-app-dev")
        XCTAssertEqual(items["redirect_uri"], "kapp-dev://oidc/callback")
        XCTAssertEqual(items["state"], "s1")
        XCTAssertEqual(items["code_challenge"], PKCE.challenge("v"))
        XCTAssertEqual(items["code_challenge_method"], "S256")
    }

    @MainActor
    func testTheCodeIsReadOnlyWhenTheStateMatches() throws {
        let callback = URL(string: "kapp-dev://oidc/callback?code=abc&state=s1")!
        XCTAssertEqual(try OIDCSignIn.code(from: callback, state: "s1"), "abc")
        XCTAssertThrowsError(try OIDCSignIn.code(from: callback, state: "other")) {
            XCTAssertEqual($0 as? MicrosoftSignInError, .failed)
        }
    }

    @MainActor
    func testADeniedConsentCountsAsCancelled() {
        let callback = URL(string: "kapp-dev://oidc/callback?error=access_denied&state=s1")!
        XCTAssertThrowsError(try OIDCSignIn.code(from: callback, state: "s1")) {
            XCTAssertEqual($0 as? MicrosoftSignInError, .cancelled)
        }
    }
}
