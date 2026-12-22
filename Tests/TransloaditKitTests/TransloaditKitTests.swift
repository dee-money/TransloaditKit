import XCTest
import TransloaditKit // ⚠️ WARNING: We are not performing a testable import here. We want to test the real public API. By doing so, we'll know very quicklly if the public API is broken. Which is very important to prevent.

final class TransloaditKitTests: XCTestCase {

    override class func setUp() {
        super.setUp()
        RequestRecorder.install()
        Transloadit.setup(with: TransloaditConfig(withKey: "configured-key", andSecret: "configured-secret"))
    }

    func testPresignedAssemblySendsParamsAndSignatureVerbatim() throws {
        let params = #"{"nonce":"a%20b%@","auth":{"expires":"2026/12/22 10:00:00+00:00","key":"server-key"},"notify_url":"https:\/\/example.com\/hook","params":{"name":"สมชาย \u0e01 é"}}"#
        let signature = "sha384:0123456789abcdef"

        let fields = try submittedFields { assembly in
            assembly.addStep(name: "ignored", options: ["robot": "/image/resize"])
            assembly.addCustomParam(key: "template_id", string: "ignored")
            assembly.setPresigned(params: params, signature: signature)
        }

        XCTAssertEqual(fields, [
            "params": params,
            "signature": signature,
            "tus_num_expected_upload_files": "1"
        ])
    }

    func testAssemblyWithoutPresignedParamsIsBuiltAndSignedFromTheConfig() throws {
        let fields = try submittedFields { assembly in
            assembly.addCustomParam(key: "template_id", string: "a-template")
        }

        let paramsData = Data(try XCTUnwrap(fields["params"]).utf8)
        let params = try XCTUnwrap(JSONSerialization.jsonObject(with: paramsData) as? [String: Any])
        XCTAssertEqual((params["auth"] as? [String: String])?["key"], "configured-key")
        XCTAssertEqual(params["template_id"] as? String, "a-template")
        XCTAssertEqual(fields["signature"]?.count, 40)
        XCTAssertEqual(fields["tus_num_expected_upload_files"], "1")
    }

    private func submittedFields(configure: (Assembly) -> Void) throws -> [String: String] {
        let requestSent = expectation(description: "assembly request sent")
        var recorded: (body: Data, contentType: String)?
        RequestRecorder.onRequest = { body, contentType in
            recorded = (body, contentType)
            requestSent.fulfill()
        }
        let assembly = Transloadit.shared.newAssembly()
        configure(assembly)
        assembly.create()
        wait(for: [requestSent], timeout: 5)

        let request = try XCTUnwrap(recorded)
        let boundary = try XCTUnwrap(request.contentType.components(separatedBy: "boundary=").last)
        let body = try XCTUnwrap(String(data: request.body, encoding: .utf8))
        var fields: [String: String] = [:]
        for part in body.components(separatedBy: "--\(boundary)").dropFirst().dropLast() {
            let sections = part.components(separatedBy: "\r\n\r\n")
            let name = try XCTUnwrap(sections[0].components(separatedBy: "name=\"").last?.dropLast())
            fields[String(name)] = String(sections[1].dropLast("\r\n".count))
        }
        return fields
    }
}

/// `Transloadit` builds its own session from `URLSessionConfiguration.default`, so the recorder has to be added to
/// that configuration to see the request.
private final class RequestRecorder: URLProtocol {

    static var onRequest: ((Data, String) -> Void)?

    static func install() {
        let original = class_getClassMethod(URLSessionConfiguration.self, #selector(getter: URLSessionConfiguration.default))!
        let replacement = class_getClassMethod(URLSessionConfiguration.self, #selector(URLSessionConfiguration.recordingDefault))!
        method_exchangeImplementations(original, replacement)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        var body = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
                body.append(buffer, count: count)
            }
            stream.close()
        }
        RequestRecorder.onRequest?(body, request.value(forHTTPHeaderField: "Content-Type") ?? "")
        client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
    }
}

private extension URLSessionConfiguration {

    @objc class func recordingDefault() -> URLSessionConfiguration {
        let configuration = recordingDefault()
        configuration.protocolClasses = [RequestRecorder.self]
        return configuration
    }
}
