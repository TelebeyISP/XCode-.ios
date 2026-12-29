import PhotosUI
import SwiftUI

/// The member's picture, in the shape of a SIM card. Bey stands in until they choose one.
struct Avatar: View {
    var size: CGFloat
    @Environment(Store.self) private var store

    private var shape: SimShape { SimShape(notch: size * 0.26, radius: size * 0.26, bend: size * 0.08) }

    var body: some View {
        picture
            .frame(width: size, height: size)
            .background(Color.sunny)
            .clipShape(shape)
            .overlay(shape.stroke(Color.primary, lineWidth: size > 50 ? 2 : 1.5))
            .contentShape(Rectangle())
    }

    @ViewBuilder private var picture: some View {
        if !store.hasAccount {
            Bey(.guest, size: size * 0.86)
        } else if let data = store.photo, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            Bey(.portrait, size: size * 0.86)
        }
    }
}

/// Bey, the Telebey character, for people without a picture. Drawn by scripts/bey.mjs.
struct Bey: View {
    enum Pose: String { case portrait, guest }
    var pose: Pose
    var size: CGFloat
    init(_ pose: Pose, size: CGFloat) {
        self.pose = pose
        self.size = size
    }

    var body: some View {
        Image("bey-\(pose.rawValue)").resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// The picture on the account page, with a menu to change it.
struct PhotoMenu: View {
    @Environment(Store.self) private var store
    @State private var choosing = false
    @State private var picked: PhotosPickerItem?
    @State private var failed = false

    var body: some View {
        Menu {
            Button { choosing = true } label: { Label(L("Choose photo"), systemImage: "photo") }
            if store.photo != nil {
                Button(role: .destructive) { store.setPhoto(nil) } label: { Label(L("Remove photo"), systemImage: "trash") }
            }
        } label: {
            Avatar(size: 64)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                        .padding(6).background(Circle().fill(Color.deep)).overlay(Circle().stroke(Color(.secondarySystemGroupedBackground), lineWidth: 2)).offset(x: 4, y: 4)
                }
        }
        .accessibilityLabel(L("Change your photo"))
        .photosPicker(isPresented: $choosing, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task { await use(item) }
        }
        .alert(L("That photo didn’t open. Try another one."), isPresented: $failed) {
            Button(L("Close"), role: .cancel) {}
        }
    }

    private func use(_ item: PhotosPickerItem) async {
        if let data = try? await item.loadTransferable(type: Data.self), let small = Photo.square(data) {
            store.setPhoto(small)
        } else {
            failed = true
        }
        picked = nil
    }
}
