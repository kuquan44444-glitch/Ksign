"""Source-level release regressions (runs without Xcode; does not replace device QA)."""
from pathlib import Path
import json
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(path):
    return (ROOT / path).read_text(encoding="utf-8")

class Release19Checks(unittest.TestCase):
    def test_install_ring_only_counts_install_stage(self):
        model = read("Ksign/Backend/Observable/InstallerStatusViewModel.swift")
        progress = model.split("var displayedInstallProgress", 1)[1].split("var statusImage", 1)[0]
        self.assertIn("if installSucceeded { return 1 }", progress)
        self.assertIn("guard case .installing = status", progress)
        self.assertNotRegex(progress, r"packageProgress|uploadProgress|overallProgress")
        self.assertIn("return min(installProgress, 0.99)", progress)
        view = read("Ksign/Views/Library/Install/InstallProgressView.swift")
        self.assertIn("!viewModel.installSucceeded", view)
        self.assertIn('if viewModel.installSucceeded', view)
        self.assertIn('else if viewModel.installFailed', view)
        self.assertIn('ProgressView()', view)

    def test_terminal_install_result_and_error_are_distinct(self):
        model = read("Ksign/Backend/Observable/InstallerStatusViewModel.swift")
        self.assertIn("case .completed(.success): return .localized", model)
        self.assertIn("case .completed(.failure), .broken: return .localized", model)
        for filename in ["InstallPreviewView.swift", "BulkInstallProgressView.swift"]:
            view = read("Ksign/Views/Library/Install/" + filename)
            self.assertIn("InstallProgressView(app: app, viewModel: viewModel)", view)
            self.assertIn("if _installationMethod == 0, case .installing", view)
            self.assertIn("viewModel.status = .broken(error)", view)
            self.assertIn("case .completed, .broken", view)

    def test_sign_confirmation_does_not_intercept_install_or_error(self):
        sign = read("Ksign/Views/Signing/SigningView.swift")
        self.assertEqual(sign.count("onSigned()"), 1)
        success = sign.split("if let error {", 1)[1].split("if signAndInstall {", 1)[1]
        self.assertRegex(success, re.compile(r'feather\.installApp".*?else if !_temporaryOptions\.onlyModify\s*\{\s*onSigned\(\)', re.S))
        host = read("Ksign/Views/Library/LibraryView.swift")
        self.assertIn("onDismiss: {", host)
        self.assertIn("guard _pendingSigningSuccess else { return }", host)
        self.assertIn('_showSigningSuccess = true', host)
        self.assertIn('Button(.localized("View Signed Apps"))', host)
        signer = read("Ksign/Utilities/FR.swift").split("static func signPackageFile(", 1)[1]
        self.assertLess(signer.index("try await handler.modify()"), signer.index("completion(nil)"))

    def test_category_is_independent_and_preserves_search(self):
        view = read("Ksign/Views/Sources/Apps/SourceAppsView.swift")
        table = read("Ksign/Views/Sources/Apps/UIKit/SourceAppsTableRepresentableView.swift")
        model = read("AltSourceKit/Sources/AltSourceKit/Models/ASRepository.swift")
        self.assertIn("var category: String?", model)
        self.assertIn("guard self != .all else { return true }", view)
        self.assertIn("return self == .other", view)
        self.assertIn("category: _category", view)
        self.assertIn("if fromAppStore", view)
        self.assertIn("|| categoryChanged", table)
        self.assertLess(table.index("guard category.includes($0.app.category)"), table.index("return searchText.isEmpty"))
        self.assertIn("switch sortOption", table)

    def test_release_notes_credits_and_localization(self):
        about = read("Ksign/Views/Settings/About/AboutNyaView.swift")
        credits = read("Ksign/Views/Settings/About/AboutView.swift")
        self.assertLess(about.index("Bundle.main.version"), about.index("What's New"))
        self.assertIn("KhoIPASupportSection(heading: false)", about)
        self.assertNotIn("github.com/sponsors", about + credits)
        self.assertIn("GNU GPL v3.0", credits)
        self.assertIn("GNU GENERAL PUBLIC LICENSE", read("LICENSE"))
        self.assertIn("khoipa-sign-semi-local", credits)
        strings = json.loads(read("Ksign/Resources/Localizable.xcstrings"))["strings"]
        for key in (
            "Installed Successfully", "Installation Failed", "Signing Successful", "View Signed Apps",
            "Sort by", "Filter by category", "All categories", "Entertainment", "Games", "Social", "Utilities",
            "Productivity", "Other / Uncategorized", "What's New", "Release 1.9 changes",
        ):
            self.assertTrue(strings[key]["localizations"]["vi"]["stringUnit"]["value"], key)

    def test_app_release_version_and_identity(self):
        project = read("Ksign.xcodeproj/project.pbxproj")
        self.assertEqual(project.count("MARKETING_VERSION = 1.9;"), 2)
        self.assertEqual(project.count("CURRENT_PROJECT_VERSION = 2;"), 2)
        self.assertEqual(project.count("PRODUCT_BUNDLE_IDENTIFIER = ua.pp.khoipa.sign;"), 2)
        self.assertEqual(project.count("INFOPLIST_KEY_CFBundleDisplayName = Ksign;"), 2)
        self.assertIn("khoipa-sign-template:", read("codemagic.yaml"))

if __name__ == "__main__":
    unittest.main()
