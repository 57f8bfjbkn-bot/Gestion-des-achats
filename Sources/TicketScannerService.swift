import UIKit
import Vision

final class TicketScannerService {
    
    /// 1. Lit le texte d'une photo de ticket via Apple Vision et reconstruit les lignes (Y, X)
    static func lireImageAvecVision(_ image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else { return "" }
        
        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: "")
                    return
                }
                
                struct BlocMot {
                    let y: CGFloat
                    let x: CGFloat
                    let h: CGFloat
                    let texte: String
                }
                
                var blocs: [BlocMot] = []
                for obs in observations {
                    if let top = obs.topCandidates(1).first {
                        let box = obs.boundingBox
                        let yHautVersBas = 1.0 - box.midY
                        blocs.append(BlocMot(y: yHautVersBas, x: box.minX, h: box.height, texte: top.string.trimmingCharacters(in: .whitespaces)))
                    }
                }
                
                guard !blocs.isEmpty else {
                    continuation.resume(returning: "")
                    return
                }
                
                blocs.sort { ($0.y, $0.x) < ($1.y, $1.x) }
                
                var lignesReconstruites: [String] = []
                var ligneCourante: [BlocMot] = [blocs[0]]
                
                for bloc in blocs.dropFirst() {
                    let yRef = ligneCourante.map(\.y).reduce(0, +) / CGFloat(ligneCourante.count)
                    let hRef = ligneCourante.map(\.h).max() ?? 0.02
                    if abs(bloc.y - yRef) <= max(hRef * 0.65, 0.012) {
                        ligneCourante.append(bloc)
                    } else {
                        ligneCourante.sort { $0.x < $1.x }
                        lignesReconstruites.append(ligneCourante.map(\.texte).joined(separator: " "))
                        ligneCourante = [bloc]
                    }
                }
                ligneCourante.sort { $0.x < $1.x }
                lignesReconstruites.append(ligneCourante.map(\.texte).joined(separator: " "))
                
                continuation.resume(returning: lignesReconstruites.joined(separator: "\n"))
            }
            
            request.recognitionLanguages = ["fr-FR", "en-US"]
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: cgImageOrientation(from: image.imageOrientation))
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
    
    /// 2. Analyse le texte extrait et retourne (Date, Articles détectés, Total officiel)
    static func analyserTexteTicket(_ texte: String) -> (Date, [ArticleDetecte], Double?) {
        var dateTrouvee = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy"
        
        if let range = texte.range(of: #"\b\d{2}\s*[/-]\s*\d{2}\s*[/-]\s*\d{4}\b"#, options: .regularExpression) {
            let cleanDate = String(texte[range]).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "/")
            if let d = formatter.date(from: cleanDate) {
                dateTrouvee = d
            }
        }
        
        var totalOfficiel: Double? = nil
        var montantTVA: Double? = nil
        let lignes = texte.components(separatedBy: .newlines)
        
        for ligne in lignes {
            let maj = ligne.uppercased()
            if maj.contains("TOTAL") && !maj.contains("SOUS") {
                if let range = ligne.range(of: #"[\d\s]+[.,]\s*\d{2}"#, options: .regularExpression) {
                    let valStr = String(ligne[range]).replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
                    totalOfficiel = Double(valStr)
                }
            } else if maj.range(of: #"\b(VAT|TVA)\b"#, options: .regularExpression) != nil {
                if let range = ligne.range(of: #"\d+(?:[.,]\d{1,2})?"#, options: .regularExpression) {
                    montantTVA = Double(String(ligne[range]).replacingOccurrences(of: ",", with: "."))
                }
            }
        }
        
        let motsFin = ["TOTAL", "SUBTOTAL", "SOUS-TOTAL", "PRICE", "SALE", "VAT", "TVA", "TAX", "TAXE", "NET A PAYER", "ESPECE", "ESPÈCE", "CARTE", "CB", "RECU", "REÇU", "RENDU"]
        let motsIgnores = ["TTC", "HT", "MONNAIE", "REMISE", "TICKET", "RECEIPT", "CAISSE", "MERCI", "THANK", "BIENVENUE", "TEL", "ADDRESS", "ADRESSE", "DATE", "MANAGER", "SHOP", "NIF", "NIS", "RC", "ART", "QTE", "DESIGNATION", "CLIENT", "DIVERS"]
        
        var articles: [ArticleDetecte] = []
        var blocDecale: [(designation: String, quantite: Double, unite: String, prixLu: Double?)] = []
        
        for ligneBrute in lignes {
            var ligne = ligneBrute.trimmingCharacters(in: .whitespacesAndNewlines)
            if ligne.isEmpty { continue }
            
            let motsLigne = ligne.uppercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            if motsLigne.contains(where: { motsFin.contains($0) }) { break }
            if motsLigne.contains(where: { motsIgnores.contains($0) }) { continue }
            
            ligne = ligne.replacingOccurrences(of: #"^[Il|]\s+"#, with: "1 ", options: .regularExpression)
            ligne = ligne.replacingOccurrences(of: #"^0(\d{2})\s+([A-Za-zÀ-ÿ])"#, with: "0.$1 $2", options: .regularExpression)
            ligne = ligne.replacingOccurrences(of: #"^([0O][.,]\d{2})([A-Za-zÀ-ÿ])"#, with: "$1 $2", options: .regularExpression)
            ligne = ligne.replacingOccurrences(of: #"(\d{2,})100\s*$"#, with: "$1.00", options: .regularExpression)
            
            // Cas A : Deux prix collés en fin de ligne
            if let m = matchRegex(ligne, pattern: #"^(\d+(?:[.,]\d+)?)\s+(.+?)\s+(\d+[.,]\d{2})\s+(\d+[.,]\d{2})\s*$"#), m.count == 5 {
                let qte = Double(m[1].replacingOccurrences(of: ",", with: ".")) ?? 1.0
                let desig = m[2].trimmingCharacters(in: CharacterSet(charactersIn: " .-:*")).capitalized
                let prixAvantDernier = Double(m[3].replacingOccurrences(of: ",", with: ".")) ?? 0.0
                let prixDernier = Double(m[4].replacingOccurrences(of: ",", with: ".")) ?? 0.0
                
                if !blocDecale.isEmpty {
                    var prixAttente = blocDecale.compactMap(\.prixLu)
                    prixAttente.append(prixAvantDernier)
                    for (idx, item) in blocDecale.enumerated() {
                        let totB = idx < prixAttente.count ? prixAttente[idx] : 0.0
                        let puB = item.quantite > 0 ? (totB / item.quantite) : totB
                        articles.append(ArticleDetecte(designation: item.designation, quantite: item.quantite, unite: item.unite, prixUnitaire: (puB * 100).rounded() / 100))
                    }
                    blocDecale.removeAll()
                }
                let pu = qte > 0 ? (prixDernier / qte) : prixDernier
                articles.append(ArticleDetecte(designation: desig, quantite: qte, unite: "U", prixUnitaire: (pu * 100).rounded() / 100))
                continue
            }
            
            // Cas B : Avec quantité au début + prix à la fin
            if let m = matchRegex(ligne, pattern: #"^(\d+(?:[.,]\d+)?)\s+(.+?)\s+(\d+(?:[.,]\d{1,2})?)\s*(?:DA|DZD|€|\$)?$"#), m.count == 4 {
                let qteStr = m[1]
                let qte = Double(qteStr.replacingOccurrences(of: ",", with: ".")) ?? 1.0
                let desig = m[2].trimmingCharacters(in: CharacterSet(charactersIn: " .-:*")).capitalized
                let totalLigne = Double(m[3].replacingOccurrences(of: ",", with: ".")) ?? 0.0
                
                if !desig.isEmpty && Int(desig) == nil && qte > 0 && qte < 1000 && totalLigne > 0 {
                    let unite = (qte < 1 || qteStr.contains(".") || qteStr.contains(",")) ? "Kg" : "U"
                    if !blocDecale.isEmpty {
                        blocDecale.append((desig, qte, unite, totalLigne))
                    } else {
                        let pu = (totalLigne / qte * 100).rounded() / 100
                        articles.append(ArticleDetecte(designation: desig, quantite: qte, unite: unite, prixUnitaire: pu))
                    }
                    continue
                }
            }
            
            // Cas C : Sans quantité au début + prix à la fin
            if let m = matchRegex(ligne, pattern: #"^([A-Za-zÀ-ÿ].+?)\s+(\d+(?:[.,]\d{1,2}))\s*(?:DA|DZD|€|\$)?$"#), m.count == 3 {
                let desig = m[1].trimmingCharacters(in: CharacterSet(charactersIn: " .-:*")).capitalized
                let prix = Double(m[2].replacingOccurrences(of: ",", with: ".")) ?? 0.0
                if desig.count >= 2 && Int(desig) == nil && prix > 0 {
                    articles.append(ArticleDetecte(designation: desig, quantite: 1.0, unite: "U", prixUnitaire: prix))
                    continue
                }
            }
            
            // Cas D : Prix seul sur une ligne
            if let m = matchRegex(ligne, pattern: #"^(\d+[.,]\d{2})\s*(?:DA|DZD|€|\$)?$"#), m.count == 2, !articles.isEmpty {
                let prix = Double(m[1].replacingOccurrences(of: ",", with: ".")) ?? 0.0
                if prix > 0 {
                    articles.append(ArticleDetecte(designation: "Article (libellé non lu)", quantite: 1.0, unite: "U", prixUnitaire: prix))
                    continue
                }
            }
            
            // Cas E : Quantité + Désignation sans prix
            if let m = matchRegex(ligne, pattern: #"^(\d+(?:[.,]\d+)?)\s+([A-Za-zÀ-ÿ].+)$"#), m.count == 3 {
                let qte = Double(m[1].replacingOccurrences(of: ",", with: ".")) ?? 1.0
                let desig = m[2].trimmingCharacters(in: CharacterSet(charactersIn: " .-:*")).capitalized
                if qte > 0 && qte < 1000 && desig.count >= 3 {
                    blocDecale.append((desig, qte, "U", nil))
                }
            }
        }
        
        for item in blocDecale {
            let totB = item.prixLu ?? 0.0
            let puB = item.quantite > 0 ? (totB / item.quantite * 100).rounded() / 100 : 0.0
            articles.append(ArticleDetecte(designation: item.designation, quantite: item.quantite, unite: item.unite, prixUnitaire: puB))
        }
        
        if let totOff = totalOfficiel, let tva = montantTVA, !articles.isEmpty {
            let somme = articles.map(\.total).reduce(0, +)
            if abs((somme + tva) - totOff) < 0.05 {
                articles.append(ArticleDetecte(categorie: "Divers", designation: "TVA / Taxe", quantite: 1.0, unite: "U", prixUnitaire: tva))
            }
        }
        
        if let totOff = totalOfficiel, !articles.isEmpty {
            let somme = articles.map(\.total).reduce(0, +)
            let ecart = ((totOff - somme) * 100).rounded() / 100
            if abs(ecart) > 0 && abs(ecart) < 1.0 {
                if let idx = articles.firstIndex(where: { $0.total.rounded() == $0.total }) {
                    let nouveauTot = articles[idx].total + ecart
                    articles[idx].prixUnitaire = (nouveauTot / articles[idx].quantite * 100).rounded() / 100
                }
            }
        }
        
        return (dateTrouvee, articles, totalOfficiel)
    }
    
    private static func matchRegex(_ text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        return (0..<match.numberOfRanges).compactMap { i in
            guard let r = Range(match.range(at: i), in: text) else { return nil }
            return String(text[r])
        }
    }
    
    private static func cgImageOrientation(from orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
