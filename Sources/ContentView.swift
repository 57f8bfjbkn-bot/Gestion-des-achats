import SwiftUI
import SwiftData
import PhotosUI

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Achat.dateAchat, order: .reverse) private var tousLesAchats: [Achat]
    
    // Saisie rapide
    @State private var dateSelectionnee = Date()
    @State private var categorie = "Alimentation"
    @State private var designation = ""
    @State private var quantiteStr = "1"
    @State private var unite = "U"
    @State private var prixStr = ""
    
    // Filtres
    @State private var modeMensuel = false
    @State private var recherche = ""
    
    // Scanner Ticket
    @State private var photoSelectionnee: PhotosPickerItem?
    @State private var afficherCamera = false
    @State private var afficherValidationTicket = false
    @State private var dateTicket = Date()
    @State private var articlesTicket: [ArticleDetecte] = []
    @State private var totalOfficielTicket: Double?
    @State private var texteBrutTicket = ""
    
    var achatsFiltres: [Achat] {
        let cal = Calendar.current
        return tousLesAchats.filter { achat in
            let matchRecherche = recherche.isEmpty || achat.designation.localizedCaseInsensitiveContains(recherche) || achat.categorie.localizedCaseInsensitiveContains(recherche)
            if !recherche.isEmpty { return matchRecherche }
            
            if modeMensuel {
                return cal.isDate(achat.dateAchat, equalTo: dateSelectionnee, toGranularity: .month)
            } else {
                return cal.isDate(achat.dateAchat, inSameDayAs: dateSelectionnee)
            }
        }
    }
    
    var totalSelection: Double {
        achatsFiltres.map(\.total).reduce(0, +)
    }
    
    var totalMois: Double {
        let cal = Calendar.current
        return tousLesAchats
            .filter { cal.isDate($0.dateAchat, equalTo: dateSelectionnee, toGranularity: .month) }
            .map(\.total).reduce(0, +)
    }
    
    var body: some View {
        NavigationStack {
            List {
                // 1. COMPTEURS RAPIDES
                Section {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(modeMensuel ? "Total Mois" : "Total Journée")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(String(format: "%.2f DA", totalSelection))
                                .font(.title3).bold().foregroundStyle(.blue)
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text("Cumul Mensuel")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(String(format: "%.2f DA", totalMois))
                                .font(.title3).bold().foregroundStyle(.green)
                        }
                    }
                    
                    DatePicker("Date", selection: $dateSelectionnee, displayedComponents: .date)
                    Picker("Affichage", selection: $modeMensuel) {
                        Text("Journée").tag(false)
                        Text("Mois entier").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                
                // 2. NOUVEL ACHAT RAPIDE
                Section("Nouvel Achat") {
                    Picker("Catégorie", selection: $categorie) {
                        ForEach(Constantes.categories, id: \.self) { Text($0) }
                    }
                    TextField("Désignation (ex: Lait, Fromage...)", text: $designation)
                        .onChange(of: designation) { _, newValue in
                            if let dernier = tousLesAchats.first(where: { $0.designation.lowercased() == newValue.lowercased() }) {
                                categorie = dernier.categorie
                                unite = dernier.unite
                                prixStr = String(format: "%.2f", dernier.prixUnitaire)
                            }
                        }
                    HStack {
                        TextField("Qté", text: $quantiteStr)
                            .keyboardType(.decimalPad)
                            .frame(width: 60)
                        Picker("", selection: $unite) {
                            ForEach(Constantes.unites, id: \.self) { Text($0) }
                        }
                        .frame(width: 90)
                        TextField("Prix U. (DA)", text: $prixStr)
                            .keyboardType(.decimalPad)
                    }
                    Button(action: ajouterAchat) {
                        Label("Ajouter l'achat", systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
                
                // 3. LISTE DES ACHATS
                Section("Détail des achats (\(achatsFiltres.count))") {
                    ForEach(achatsFiltres) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.designation).font(.headline)
                                Text("\(item.categorie) • \(String(format: "%.2f", item.quantite)) \(item.unite) × \(String(format: "%.2f", item.prixUnitaire)) DA")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.2f DA", item.total))
                                .bold().foregroundStyle(.primary)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            context.delete(achatsFiltres[index])
                        }
                    }
                }
            }
            .searchable(text: $recherche, prompt: "Rechercher un article...")
            .navigationTitle("Achats Maison")
            .toolbar {
                // Bouton Scanner Ticket (Caméra ou Galerie)
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button { afficherCamera = true } label: {
                            Label("Prendre une photo", systemImage: "camera")
                        }
                        PhotosPicker(selection: $photoSelectionnee, matching: .images) {
                            Label("Choisir dans la galerie", systemImage: "photo")
                        }
                    } label: {
                        Label("Scanner Ticket", systemImage: "doc.text.viewfinder")
                    }
                }
                
                // Bouton Export PDF
                ToolbarItem(placement: .topBarTrailing) {
                    if let url = PDFGenerator.genererFichePDF(
                        titre: modeMensuel ? "FICHE MENSUELLE" : "FICHE JOURNALIÈRE",
                        sousTitre: dateSelectionnee.formatted(date: .numeric, time: .omitted),
                        achats: achatsFiltres
                    ), !achatsFiltres.isEmpty {
                        ShareLink(item: url) {
                            Label("PDF", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .onChange(of: photoSelectionnee) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self),
                       let uiImage = UIImage(data: data) {
                        await traiterPhotoTicket(uiImage)
                    }
                }
            }
            .sheet(isPresented: $afficherCamera) {
                CameraPicker { image in
                    Task { await traiterPhotoTicket(image) }
                }
            }
            .sheet(isPresented: $afficherValidationTicket) {
                ValidationTicketSheet(
                    dateTicket: $dateTicket,
                    articles: $articlesTicket,
                    totalOfficiel: totalOfficielTicket,
                    texteBrut: texteBrutTicket
                ) {
                    for art in articlesTicket where art.prixUnitaire > 0 {
                        let nouveau = Achat(dateAchat: dateTicket, categorie: art.categorie, designation: art.designation, quantite: art.quantite, unite: art.unite, prixUnitaire: art.prixUnitaire)
                        context.insert(nouveau)
                    }
                    dateSelectionnee = dateTicket
                }
            }
        }
    }
    
    private func ajouterAchat() {
        let qte = Double(quantiteStr.replacingOccurrences(of: ",", with: ".")) ?? 0
        let pu = Double(prixStr.replacingOccurrences(of: ",", with: ".")) ?? 0
        guard !designation.isEmpty, qte > 0, pu > 0 else { return }
        
        let achat = Achat(dateAchat: dateSelectionnee, categorie: categorie, designation: designation, quantite: qte, unite: unite, prixUnitaire: pu)
        context.insert(achat)
        designation = ""
        quantiteStr = "1"
        prixStr = ""
    }
    
    @MainActor
    private func traiterPhotoTicket(_ image: UIImage) async {
        if let texte = try? await TicketScannerService.lireImageAvecVision(image) {
            texteBrutTicket = texte
            let (dt, arts, tot) = TicketScannerService.analyserTexteTicket(texte)
            dateTicket = dt
            articlesTicket = arts
            totalOfficielTicket = tot
            afficherValidationTicket = true
        }
    }
}

// --- VUE DE VÉRIFICATION DU TICKET AVANT IMPORT ---
struct ValidationTicketSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var dateTicket: Date
    @Binding var articles: [ArticleDetecte]
    let totalOfficiel: Double?
    let texteBrut: String
    let onValider: () -> Void
    
    var totalImport: Double { articles.map(\.total).reduce(0, +) }
    
    var body: some View {
        NavigationStack {
            List {
                Section("Infos Ticket") {
                    DatePicker("Date du ticket", selection: $dateTicket, displayedComponents: .date)
                    HStack {
                        Text("Import : \(String(format: "%.2f DA", totalImport))").bold()
                        Spacer()
                        if let off = totalOfficiel {
                            Text("Ticket : \(String(format: "%.2f DA", off))")
                                .foregroundStyle(abs(off - totalImport) < 0.05 ? .green : .orange)
                                .bold()
                        }
                    }
                }
                Section("Articles détectés (\(articles.count))") {
                    ForEach($articles) { $art in
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Désignation", text: $art.designation).font(.headline)
                            HStack {
                                TextField("Qté", value: $art.quantite, format: .number)
                                    .keyboardType(.decimalPad).frame(width: 60)
                                Text(art.unite)
                                Spacer()
                                TextField("P.U", value: $art.prixUnitaire, format: .number)
                                    .keyboardType(.decimalPad).frame(width: 80)
                                Text("= \(String(format: "%.2f", art.total)) DA").bold()
                            }
                        }
                    }
                    .onDelete { articles.remove(atOffsets: $0) }
                }
            }
            .navigationTitle("Vérification Ticket")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Importer") {
                        onValider()
                        dismiss()
                    }
                }
            }
        }
    }
}

// --- CAMÉRA NATIVE IPHONE ---
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    
    class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }
    }
}
