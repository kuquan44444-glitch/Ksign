//
//  ZsignHandler.swift
//  Feather
//
//  Created by samara on 17.04.2025.
//

import Foundation
import ZsignSwift
import UIKit

final class ZsignHandler {
	private var _appUrl: URL
	private var _options: Options
	private var _certificate: CertificatePair?
	
	init(
		appUrl: URL,
		options: Options = OptionsManager.shared.options,
		cert: CertificatePair? = nil
	) {
		self._appUrl = appUrl
		self._options = options
		self._certificate = cert
	}
	
	func disinject() async throws {
		guard !_options.disInjectionFiles.isEmpty else {
			return
		}
		
		let bundle = Bundle(url: _appUrl)
		let execPath = _appUrl.appendingPathComponent(bundle?.exec ?? "").relativePath
		
		if !Zsign.removeDylibs(appExecutable: execPath, using: _options.disInjectionFiles) {
			throw SigningFileHandlerError.disinjectFailed
		}
	}
	
	func sign() async throws {
		guard let cert = _certificate else {
			throw SigningFileHandlerError.missingCertifcate
		}
        guard let profile = Storage.shared.getFile(.provision, from: cert),
              let expectedProfile = try? Data(contentsOf: profile),
              !expectedProfile.isEmpty else {
            throw SigningFileHandlerError.missingProvisioningProfile
        }
        guard let key = Storage.shared.getFile(.certificate, from: cert),
              FileManager.default.isReadableFile(atPath: key.path) else {
            throw SigningFileHandlerError.missingCertifcate
        }

        var callbackSucceeded = false
        let signed = Zsign.sign(
            appPath: _appUrl.relativePath,
            provisionPath: profile.path,
            p12Path: key.path,
            p12Password: cert.password ?? "",
            entitlementsPath: _options.appEntitlementsFile?.path ?? "",
            customIdentifier: _options.appIdentifier ?? "",
            customName: _options.appName ?? "",
            customVersion: _options.appVersion ?? "",
            // In pinned Zsign 6ffe703, true writes the supplied profile in SignFolder.
            // Do not infer the flag's behavior from the Swift parameter name.
            removeProvision: true,
            completion: { success, error in
                callbackSucceeded = success && error == nil
            }
        )
        guard signed, callbackSucceeded else {
            throw SigningFileHandlerError.signFailed
        }
        let embedded = _appUrl.appendingPathComponent("embedded.mobileprovision")
        guard let actualProfile = try? Data(contentsOf: embedded),
              actualProfile == expectedProfile else {
            throw SigningFileHandlerError.provisioningProfileNotEmbedded
        }
        let resources = _appUrl.appendingPathComponent("_CodeSignature/CodeResources")
        guard FileManager.default.isReadableFile(atPath: resources.path) else {
            throw SigningFileHandlerError.signFailed
        }
    }
	
	func adhocSign() async throws {
        var callbackSucceeded = false
        let signed = Zsign.sign(
			appPath: _appUrl.relativePath,
			entitlementsPath: _options.appEntitlementsFile?.path ?? "",
			customIdentifier: _options.appIdentifier ?? "",
			customName: _options.appName ?? "",
			customVersion: _options.appVersion ?? "",
			adhoc: true,
            removeProvision: false,
            completion: { success, error in
                callbackSucceeded = success && error == nil
            }
        )
        guard signed, callbackSucceeded else {
            throw SigningFileHandlerError.signFailed
        }
             
	}
}
