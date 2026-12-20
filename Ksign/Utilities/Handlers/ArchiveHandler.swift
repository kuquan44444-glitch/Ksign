//
//  ArchiveHandler.swift
//  Feather
//
//  Created by samara on 22.04.2025.
//

import Foundation
import UIKit.UIApplication
import Zip
import SwiftUI
import IDeviceSwift

final class ArchiveHandler: NSObject {
	@ObservedObject var viewModel: InstallerStatusViewModel
	
	private let _fileManager = FileManager.default
	private let _uuid = UUID().uuidString
	private var _payloadUrl: URL?
	
	private var _app: AppInfoPresentable
	private let _uniqueWorkDir: URL
	
	init(app: AppInfoPresentable, viewModel: InstallerStatusViewModel) {
		self.viewModel = viewModel
		self._app = app
		self._uniqueWorkDir = _fileManager.temporaryDirectory
			.appendingPathComponent("FeatherInstall_\(_uuid)", isDirectory: true)
		
		super.init()
	}
	
	func move() async throws {
		guard let appUrl = Storage.shared.getAppDirectory(for: _app) else {
			throw SigningFileHandlerError.appNotFound
		}
		
		let payloadUrl = _uniqueWorkDir.appendingPathComponent("Payload")
		let movedAppURL = payloadUrl.appendingPathComponent(appUrl.lastPathComponent)

		try _fileManager.createDirectoryIfNeeded(at: payloadUrl)
		
		try _fileManager.copyItem(at: appUrl, to: movedAppURL)
		_payloadUrl = payloadUrl
	}
	
	func archive() async throws -> URL {
		return try await Task.detached(priority: .background) { [self] in
			guard let payloadUrl = await self._payloadUrl else {
				throw SigningFileHandlerError.appNotFound
			}
			
			let zipUrl = self._uniqueWorkDir.appendingPathComponent("Archive.zip")
			let ipaUrl = self._uniqueWorkDir.appendingPathComponent("Archive.ipa")
			
			try await Zip.zipFiles(
				paths: [payloadUrl],
				zipFilePath: zipUrl,
				password: nil,
				compression: ArchiveHandler.compressionLevel(),
				progress: { progress in
					
					Task { @MainActor in
						self.viewModel.packageProgress = progress
					}
				})
			
			try FileManager.default.moveItem(at: zipUrl, to: ipaUrl)
			return ipaUrl
		}.value
	}
	
	func moveToArchive(_ package: URL, shouldOpen: Bool = false) async throws -> URL? {
		let appendingString = "\(_app.name!)_\(_app.version!)_\(Int(Date().timeIntervalSince1970)).ipa"
		let dest = _fileManager.archives.appendingPathComponent(appendingString)
		
		try? _fileManager.moveItem(
			at: package,
			to: dest
		)
		
		if shouldOpen {
			await MainActor.run {
				UIApplication.open(FileManager.default.archives.toSharedDocumentsURL()!)
			}
		}
		
		return dest
	}
	
    static func compressionLevel(defaults: UserDefaults = .standard) -> ZipCompression {
        guard let rawValue = defaults.object(forKey: "Feather.compressionLevel") as? Int,
              let level = ZipCompression(rawValue: rawValue) else {
            return .DefaultCompression
        }
        return level
    }

    private static func preparedURL(for appURL: URL) -> URL {
        appURL.deletingLastPathComponent().appendingPathComponent(".Prepared.ipa")
    }

    // Each signed result has its own UUID folder. Deleting the result also deletes this IPA.
    static func prepareSignedApp(at appURL: URL) async throws {
        let compression = compressionLevel()
        try await Task.detached(priority: .userInitiated) {
            let files = FileManager.default
            let work = files.temporaryDirectory.appendingPathComponent("KsignPrepare-\(UUID().uuidString)", isDirectory: true)
            defer { try? files.removeItem(at: work) }
            let payload = work.appendingPathComponent("Payload", isDirectory: true)
            try files.createDirectory(at: payload, withIntermediateDirectories: true)
            try files.copyItem(at: appURL, to: payload.appendingPathComponent(appURL.lastPathComponent))
            let zip = work.appendingPathComponent("Prepared.zip")
            try await Zip.zipFiles(paths: [payload], zipFilePath: zip, password: nil, compression: compression, progress: nil)
            var output = ArchiveHandler.preparedURL(for: appURL)
            // Publish only the completed archive, never a partial file.
            try files.moveItem(at: zip, to: output)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? output.setResourceValues(values)
        }.value
    }

    func packageForInstall() async throws -> URL {
        if _app.isSigned, let appURL = Storage.shared.getAppDirectory(for: _app) {
            let prepared = Self.preparedURL(for: appURL)
            if let info = try? prepared.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
               info.isRegularFile == true, (info.fileSize ?? 0) > 0 {
                return prepared
            }
        }
        // Older signed entries, or an interrupted prepack, still install using the old path.
        try await move()
        return try await archive()
    }
}
