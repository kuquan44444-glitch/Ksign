//
//  StatusViewModel.swift
//  Feather
//
//  Created by samara on 24.04.2025.
//

import Foundation
import Combine
import IDeviceSwift

extension InstallerStatusViewModel {
	var installSucceeded: Bool {
		if case .completed(.success) = status { return true }
		return false
	}

	var installFailed: Bool {
		switch status {
		case .completed(.failure), .broken: return true
		default: return false
		}
	}

	// Preparation and payload transfer are separate phases, not part of the install ring.
	var displayedInstallProgress: Double? {
		if installSucceeded { return 1 }
		guard case .installing = status, installProgress.isFinite, installProgress > 0 else { return nil }
		// Reserve the full ring for a successful terminal status.
		return min(installProgress, 0.99)
	}

	
	var statusImage: String {
		switch status {
		case .none: return "archivebox.fill"
		case .ready: return "app.gift"
		case .sendingManifest, .sendingPayload: return "paperplane.fill"
		case .installing: return "square.and.arrow.down"
		case .completed(.success): return "app.badge.checkmark"
		case .completed(.failure), .broken: return "exclamationmark.triangle.fill"
		}
	}
	
	var statusLabel: String {
		switch status {
		case .none: return "Packaging"
		case .ready: return "Ready"
		case .sendingManifest: return "Sending Manifest"
		case .sendingPayload: return "Sending Payload"
		case .installing: return "Installing"
		case .completed(.success): return .localized("Installed Successfully")
		case .completed(.failure), .broken: return .localized("Installation Failed")
		}
	}
}
