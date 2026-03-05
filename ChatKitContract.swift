//
//  ChatKitContract.swift
//  ChatKit
//

import Foundation
import DataKit

public struct ChatKitContract: @unchecked Sendable {
    public static let shared = ChatKitContract()
    public let contract: PackageContract
    
    private init() { contract = Self.loadContract() }
    
    public func register() async {
        // Attempt to attach the package, retrying once if it fails.
        do {
            try await PackageOrchestrator.shared.attachPackage(contract)
        } catch {
            // Retry once after a short delay
            try? await Task.sleep(nanoseconds: 150_000_000) // 150ms
            do {
                try await PackageOrchestrator.shared.attachPackage(contract)
            } catch {
                // Swallow error to avoid blocking indexing; optionally log.
                #if DEBUG
                print("[ChatKitContract] attachPackage failed: \(error)")
                #endif
            }
        }
        // Proceed with indexing even if attach fails so that the package becomes discoverable.
        await MLIndexer.shared.indexPackage(contract)
    }
    
    private static func loadContract() -> PackageContract {
        let bundle = Self.resourcesBundle
        return PackageContract(
            manifest: loadJSON(PackageManifestSchema.self, "Package.manifest", bundle) ?? PackageManifestSchema(id: "com.flowkit.chatkit", name: "ChatKit", category: PackageCategory.ai),
            capabilities: loadJSON(PackageCapabilities.self, "Package.capabilities", bundle) ?? PackageCapabilities(),
            state: loadJSON(PackageStateSchema.self, "Package.state", bundle) ?? PackageStateSchema(),
            actions: loadJSON(PackageActions.self, "Package.actions", bundle) ?? PackageActions(),
            ui: loadJSON(PackageUI.self, "Package.ui", bundle) ?? PackageUI(),
            agents: loadJSON(PackageAgents.self, "Package.agents", bundle) ?? PackageAgents(),
            workflows: loadJSON(PackageWorkflows.self, "Package.workflows", bundle) ?? PackageWorkflows()
        )
    }
    
    private static func loadJSON<T: Decodable>(_ type: T.Type, _ name: String, _ bundle: Bundle) -> T? {
        // Try standard JSON file first
        if let url = bundle.url(forResource: name, withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            if let decoded = try? JSONDecoder().decode(type, from: data) {
                return decoded
            } else {
                #if DEBUG
                if let sample = String(data: data, encoding: .utf8) {
                    print("[ChatKitContract] Failed to decode \(name).json. Sample: \(sample.prefix(200))…")
                } else {
                    print("[ChatKitContract] Failed to decode \(name).json (non-UTF8 data)")
                }
                #endif
            }
        }
        // Fallback: look for a raw string resource (e.g., in asset catalogs or strings files) without extension
        if let path = bundle.path(forResource: name, ofType: nil),
           let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
           let decoded = try? JSONDecoder().decode(type, from: data) {
            return decoded
        }
        if let stringPath = bundle.path(forResource: name, ofType: "txt"),
           let stringData = try? Data(contentsOf: URL(fileURLWithPath: stringPath)),
           let decoded = try? JSONDecoder().decode(type, from: stringData) {
            return decoded
        }
        // Last resort: try loading from main bundle if different
        if bundle != .main,
           let url = Bundle.main.url(forResource: name, withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(type, from: data) {
            return decoded
        }
        return nil
    }
}
fileprivate extension ChatKitContract {
    private final class _BundleToken {}

    static var resourcesBundle: Bundle {
        // Prefer the bundle that defines this type (e.g., a framework)
        let frameworkBundle = Bundle(for: _BundleToken.self)

        // If the framework has a resources URL, use it directly
        if frameworkBundle.resourceURL != nil { return frameworkBundle }

        // Try common embedded resources bundle names (SwiftPM and conventional)
        let candidates: [String] = [
            // SwiftPM often synthesizes a separate resources bundle named <Module>_<Module>
            "DataKit_DataKit",
            "ChatKit_ChatKit",

            // Conventional resources bundle names
            "DataKitResources",
            "ChatKitResources",
            "Resources"
        ]

        for name in candidates {
            if let url = frameworkBundle.url(forResource: name, withExtension: "bundle"),
               let bundle = Bundle(url: url) {
                return bundle
            }
        }

        // Fallback to main bundle so JSON files in the app target can still be found.
        return .main
    }
}

