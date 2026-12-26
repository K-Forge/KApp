import MSAL
import XCTest
@testable import KApp

/// What Microsoft's errors mean for the person, and the words each one gets. No Microsoft involved: the
/// classification is a pure function of what MSAL reports.
final class MSALSignInTests: XCTestCase {

    private func classify(domain: String = MSALErrorDomain, code: Int = MSALError.internal.rawValue,
                          oauth: String? = nil, url: Int? = nil) -> MicrosoftSignInError {
        MSALMicrosoftSignIn.classify(domain: domain, code: code, oauthError: oauth, urlErrorCode: url)
    }

    func testBackingOutIsNotAnError() {
        XCTAssertEqual(classify(code: MSALError.userCanceled.rawValue), .cancelled)
    }

    func testNoConnectionIsToldApartFromAServerThatDoesNotAnswer() {
        XCTAssertEqual(classify(url: NSURLErrorNotConnectedToInternet), .noNetwork)
        XCTAssertEqual(classify(url: NSURLErrorDataNotAllowed), .noNetwork)
        XCTAssertEqual(classify(url: NSURLErrorNetworkConnectionLost), .noNetwork)
        XCTAssertEqual(classify(url: NSURLErrorTimedOut), .unreachable)
        XCTAssertEqual(classify(url: NSURLErrorCannotConnectToHost), .unreachable)
    }

    func testAnAccountMicrosoftRefusesIsRefused() {
        XCTAssertEqual(classify(code: MSALError.serverError.rawValue, oauth: "access_denied"), .refused)
        XCTAssertEqual(classify(code: MSALError.interactionRequired.rawValue, oauth: "invalid_grant"), .refused)
    }

    func testAnythingElseIsAFailure() {
        XCTAssertEqual(classify(), .failed)
        XCTAssertEqual(classify(domain: "SomethingElse", oauth: "access_denied"), .failed)
    }

    func testTheRedirectIsTheOneRegisteredForTheBundleIdentifier() {
        XCTAssertEqual(MSALMicrosoftSignIn.redirectURI(bundleIdentifier: "co.edu.konradlorenz.kapp"),
                       "msauth.co.edu.konradlorenz.kapp://auth")
    }

    func testTheBuiltAppDeclaresTheRedirectScheme() throws {
        let types = try XCTUnwrap(Bundle.main.infoDictionary?["CFBundleURLTypes"] as? [[String: Any]])
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains("msauth.\(try XCTUnwrap(Bundle.main.bundleIdentifier))"))
        // MSAL refuses to start without these two.
        let queried = try XCTUnwrap(Bundle.main.infoDictionary?["LSApplicationQueriesSchemes"] as? [String])
        XCTAssertTrue(queried.contains("msauthv2") && queried.contains("msauthv3"))
    }

    // MARK: - Words

    func testEachWayTheSignInCanStopShortHasItsOwnMessage() {
        XCTAssertEqual(SignInError(MicrosoftSignInError.noNetwork), .noNetwork)
        XCTAssertEqual(SignInError(MicrosoftSignInError.refused), .microsoftRefused)
        XCTAssertEqual(SignInError(MicrosoftSignInError.unreachable), .offline)
        XCTAssertEqual(SignInError(APIError.offline), .offline)
        XCTAssertEqual(SignInError(APIError.unauthorized), .rejected)
        XCTAssertEqual(SignInError(APIError.forbidden), .deactivated)
        let messages = [SignInError.noNetwork, .microsoftRefused, .offline, .rejected, .deactivated, .failed].map(\.message)
        XCTAssertEqual(Set(messages).count, messages.count)
    }

    func testMessagesCarryNoIdentifier() {
        let all = [SignInError.noNetwork, .microsoftRefused, .offline, .rejected, .deactivated, .failed].map(\.message)
        XCTAssertTrue(all.allSatisfy { !$0.contains("@") && !$0.contains("login.microsoftonline") })
    }
}

/// The log says which side a sign-in stopped at, with no identifier in it.
final class SignInLogTests: XCTestCase {
    func testItSaysWhetherMicrosoftOrTheServerStopped() {
        XCTAssertEqual(SignInError.logLine(MicrosoftSignInError.noNetwork), "stopped at Microsoft: noNetwork")
        XCTAssertEqual(SignInError.logLine(MicrosoftSignInError.refused), "stopped at Microsoft: refused")
        XCTAssertEqual(SignInError.logLine(APIError.offline), "stopped at the KApp server: unreachable")
        XCTAssertEqual(SignInError.logLine(APIError.server(status: 503)), "stopped at the KApp server: server error, status 503")
        XCTAssertEqual(SignInError.logLine(APIError.unauthorized), "stopped at the KApp server: refused the ID token (401)")
        XCTAssertEqual(SignInError.logLine(APIError.forbidden), "stopped at the KApp server: account deactivated (403)")
        XCTAssertEqual(SignInError.logLine(CancellationError()), "stopped inside the app")
    }

    func testAServerMessageNeverReachesTheLog() {
        XCTAssertFalse(SignInError.logLine(APIError.badRequest("ana@example.org")).contains("ana@"))
    }
}
