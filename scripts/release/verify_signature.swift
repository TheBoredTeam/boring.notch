import CryptoKit
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 4,
      let keyData = Data(base64Encoded: arguments[2]),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
      let signature = Data(base64Encoded: arguments[3]),
      let update = FileManager.default.contents(atPath: arguments[1])
else {
    print("Usage: verify_signature.swift <update file> <public key> <signature>")
    exit(2)
}

guard key.isValidSignature(signature, for: update) else {
    print("error: the update signature does not match the public key in the app")
    exit(1)
}
print("The update signature matches the public key in the app")
