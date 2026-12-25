import AppKit

/// Fenêtre « À propos » standard ; l'icône, le nom, la version et le copyright viennent du bundle.
@MainActor
enum AboutPanel {
    static func show() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    private static var credits: NSAttributedString {
        let text = NSMutableAttributedString()

        func add(_ string: String, color: NSColor = .labelColor, link: String? = nil) {
            var attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: color,
            ]
            if let link { attributes[.link] = URL(string: link) }
            text.append(NSAttributedString(string: string, attributes: attributes))
        }

        add("Récupère les ePub synchronisés par l'application reMarkable, "
            + "pour les exporter ou les envoyer vers Livres.\n")
        add("Créé par Jean Roussie\u{2028}")
        add("Code source", link: "https://github.com/johnburnout/RemarkEpub")
        add("  ·  ", color: .secondaryLabelColor)
        add("Signaler un problème", link: "https://github.com/johnburnout/RemarkEpub/issues")
        add("\n")
        add("Logiciel libre sous ", color: .secondaryLabelColor)
        add("licence GPL-3.0", link: "https://www.gnu.org/licenses/gpl-3.0.html")
        add(", fourni sans garantie.\u{2028}", color: .secondaryLabelColor)
        add("Application indépendante, sans lien avec reMarkable AS ni Apple.", color: .secondaryLabelColor)

        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        // Plus fin qu'une ligne vide : au-delà, le panneau coupe la dernière ligne.
        centered.paragraphSpacing = 5
        text.addAttribute(.paragraphStyle, value: centered, range: NSRange(location: 0, length: text.length))
        return text
    }
}
