import UIKit

final class PDFGenerator {
    static func genererFichePDF(titre: String, sousTitre: String, achats: [Achat]) -> URL? {
        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        
        let df = DateFormatter()
        df.dateFormat = "dd/MM/yyyy"
        
        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            var y: CGFloat = 40
            
            let titreAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 16),
                .foregroundColor: UIColor(red: 0.12, green: 0.23, blue: 0.54, alpha: 1)
            ]
            let sousTitreAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11),
                .foregroundColor: UIColor.darkGray
            ]
            let headerAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 9),
                .foregroundColor: UIColor.white
            ]
            let cellAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 9),
                .foregroundColor: UIColor.black
            ]
            
            titre.draw(at: CGPoint(x: 40, y: y), withAttributes: titreAttr)
            y += 24
            sousTitre.draw(at: CGPoint(x: 40, y: y), withAttributes: sousTitreAttr)
            y += 28
            
            // En-tête tableau
            let headerRect = CGRect(x: 35, y: y, width: 525, height: 22)
            UIColor(red: 0.12, green: 0.25, blue: 0.69, alpha: 1).setFill()
            UIRectFill(headerRect)
            
            "Date".draw(at: CGPoint(x: 40, y: y + 5), withAttributes: headerAttr)
            "Catégorie".draw(at: CGPoint(x: 105, y: y + 5), withAttributes: headerAttr)
            "Désignation".draw(at: CGPoint(x: 195, y: y + 5), withAttributes: headerAttr)
            "Qté".draw(at: CGPoint(x: 365, y: y + 5), withAttributes: headerAttr)
            "P.U".draw(at: CGPoint(x: 425, y: y + 5), withAttributes: headerAttr)
            "Total (DA)".draw(at: CGPoint(x: 485, y: y + 5), withAttributes: headerAttr)
            y += 24
            
            var totalGeneral = 0.0
            for (index, item) in achats.enumerated() {
                if y > 770 {
                    ctx.beginPage()
                    y = 40
                }
                if index % 2 == 1 {
                    UIColor(white: 0.96, alpha: 1).setFill()
                    UIRectFill(CGRect(x: 35, y: y - 2, width: 525, height: 18))
                }
                df.string(from: item.dateAchat).draw(at: CGPoint(x: 40, y: y), withAttributes: cellAttr)
                String(item.categorie.prefix(15)).draw(at: CGPoint(x: 105, y: y), withAttributes: cellAttr)
                String(item.designation.prefix(28)).draw(at: CGPoint(x: 195, y: y), withAttributes: cellAttr)
                String(format: "%.2f %@", item.quantite, item.unite).draw(at: CGPoint(x: 365, y: y), withAttributes: cellAttr)
                String(format: "%.2f", item.prixUnitaire).draw(at: CGPoint(x: 425, y: y), withAttributes: cellAttr)
                String(format: "%.2f", item.total).draw(at: CGPoint(x: 485, y: y), withAttributes: cellAttr)
                
                totalGeneral += item.total
                y += 18
            }
            
            y += 15
            let totalText = String(format: "MONTANT TOTAL : %.2f DA", totalGeneral)
            totalText.draw(at: CGPoint(x: 360, y: y), withAttributes: [
                .font: UIFont.boldSystemFont(ofSize: 13),
                .foregroundColor: UIColor(red: 0.12, green: 0.23, blue: 0.54, alpha: 1)
            ])
        }
        
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Fiche_Achats.pdf")
        try? data.write(to: url)
        return url
    }
}
