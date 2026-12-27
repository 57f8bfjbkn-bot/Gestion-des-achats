import Foundation
import SwiftData

@Model
final class Achat {
    var dateAchat: Date
    var categorie: String
    var designation: String
    var quantite: Double
    var unite: String
    var prixUnitaire: Double
    
    var total: Double {
        quantite * prixUnitaire
    }
    
    init(dateAchat: Date = .now, categorie: String = "Alimentation", designation: String, quantite: Double = 1.0, unite: String = "U", prixUnitaire: Double) {
        self.dateAchat = dateAchat
        self.categorie = categorie
        self.designation = designation
        self.quantite = quantite
        self.unite = unite
        self.prixUnitaire = prixUnitaire
    }
}

struct ArticleDetecte: Identifiable {
    let id = UUID()
    var categorie: String = "Alimentation"
    var designation: String
    var quantite: Double
    var unite: String
    var prixUnitaire: Double
    
    var total: Double {
        quantite * prixUnitaire
    }
}

enum Constantes {
    static let categories = [
        "Alimentation", "Boucherie / Poisson", "Fruits & Légumes",
        "Factures & Maison", "Entretien & Hygiène", "Santé", "Transport", "Divers"
    ]
    static let unites = ["U", "Kg", "g", "L", "Pce", "Boîte", "Sac", "Paquet"]
}
