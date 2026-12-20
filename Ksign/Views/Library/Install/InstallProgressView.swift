//
//  InstallProgressView.swift
//  Feather
//
//  Created by samara on 23.04.2025.
//

import SwiftUI
import IDeviceSwift

struct InstallProgressView: View {
	var app: AppInfoPresentable
	@ObservedObject var viewModel: InstallerStatusViewModel

	var body: some View {
		let progress = viewModel.displayedInstallProgress
		ZStack {
			if let progress, !viewModel.installSucceeded {
				FRAppIconView(app: app)
					.opacity(0.22)
					.frame(width: 54, height: 54)
				FRAppIconView(app: app)
					.frame(width: 54, height: 54)
					.mask(PieShape(progress: progress))
			} else {
				FRAppIconView(app: app)
					.opacity(viewModel.installFailed ? 0.65 : 1)
					.frame(width: 54, height: 54)
			}

			if viewModel.installSucceeded {
				_badge("checkmark.circle.fill", color: .green)
			} else if viewModel.installFailed {
				_badge("exclamationmark.circle.fill", color: .red)
			} else if progress == nil {
				ProgressView().controlSize(.small).offset(x: 23, y: 23)
			}
		}
		.animation(.easeInOut(duration: 0.2), value: progress)
		.accessibilityHidden(true)
	}

	private func _badge(_ systemImage: String, color: Color) -> some View {
		Image(systemName: systemImage)
			.symbolRenderingMode(.palette)
			.foregroundStyle(.white, color)
			.font(.system(size: 18, weight: .semibold))
			.offset(x: 23, y: 23)
	}

	struct PieShape: Shape {
		var progress: Double
		
		func path(in rect: CGRect) -> Path {
			var path = Path()
			let center = CGPoint(x: rect.midX, y: rect.midY)
			let radius = min(rect.width, rect.height) / 2
			let startAngle = Angle(degrees: -90)
			let endAngle = Angle(degrees: -90 + progress * 360)
			
			path.move(to: center)
			path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
			path.closeSubpath()
			
			return path
		}
		
		var animatableData: Double {
			get { progress }
			set { progress = newValue }
		}
	}
}
