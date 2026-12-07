import MapKit
import SwiftUI

struct MapDemoView: View {
    @StateObject private var gps = GPSModel()
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var style = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            Map(position: $position) {
                UserAnnotation()
            }
            .mapStyle(mapStyle)
            .mapControls {
                MapUserLocationButton()
                MapCompass()
                MapScaleView()
                MapPitchToggle()
            }
            Picker("סגנון", selection: $style) {
                Text("רגיל").tag(0)
                Text("לוויין").tag(1)
                Text("משולב").tag(2)
            }
            .pickerStyle(.segmented)
            .padding()
        }
        .navigationTitle("מפה")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: gps.start)
        .onDisappear(perform: gps.stop)
    }

    private var mapStyle: MapStyle {
        switch style {
        case 1: return .imagery(elevation: .realistic)
        case 2: return .hybrid(elevation: .realistic)
        default: return .standard(elevation: .realistic)
        }
    }
}
