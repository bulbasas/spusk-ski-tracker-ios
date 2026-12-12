import MapKit
import SpuskCore
import SwiftUI

/// The day on the map: runs are coloured by speed, lifts are grey. The map itself comes from Apple
/// and needs the internet; the track is drawn without it too.
struct TrackMap: View {
    let parts: [TrackPart]

    private static let colors: [Color] = [.vertical, .time, .turns, .stop]
    private static let legend = ["до 30", "30–50", "50–70", "от 70 км/ч"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Map {
                ForEach(parts.indices, id: \.self) { i in
                    MapPolyline(coordinates: coordinates(parts[i]))
                        .stroke(color(parts[i]), lineWidth: parts[i].band == nil ? 2 : 4)
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .frame(height: 440)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            HStack(spacing: 10) {
                ForEach(Self.legend.indices, id: \.self) { mark(Self.colors[$0], Self.legend[$0]) }
                mark(.dim, "подъём")
            }
            .padding(.horizontal, 8)
        }
    }

    private func coordinates(_ part: TrackPart) -> [CLLocationCoordinate2D] {
        part.places.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
    }

    private func color(_ part: TrackPart) -> Color {
        part.band.map { Self.colors[min($0, Self.colors.count - 1)] } ?? .dim
    }

    private func mark(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(text).font(.footnote).foregroundStyle(Color.dim).lineLimit(1).fixedSize()
        }
    }
}
