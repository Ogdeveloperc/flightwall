import Foundation
import Testing
@testable import Flightwall

struct SourceTests {
    /// A trimmed real answer from api.adsb.lol; it shares adsb.fi's readsb format.
    private let sample = #"""
{"msg": "No error", "now": 1797877962500, "ac": [{"hex": "4d23bb", "type": "adsb_icao", "flight": "MNS503  ", "r": "9H-MMO", "t": "A320", "alt_baro": 8825, "alt_geom": 9100, "gs": 274.2, "ias": 251, "tas": 288, "mach": 0.444, "wd": 233, "ws": 16, "oat": 4, "tat": 15, "track": 257.79, "track_rate": -0.03, "roll": -0.35, "mag_heading": 250.31, "true_heading": 256.38, "baro_rate": 2912, "geom_rate": 2944, "squawk": "5351", "category": "A0", "nav_qnh": 1019.0, "nav_altitude_mcp": 13008, "lat": 41.108792, "lon": 28.586988, "nic": 8, "rc": 186, "seen_pos": 0.382, "version": 0, "nac_p": 8, "nac_v": 2, "sil": 2, "sil_type": "unknown", "alert": 0, "spi": 0, "mlat": [], "tisb": [], "messages": 2380, "seen": 0.4, "rssi": -3.5, "dst": 19.77, "dir": 289.4}, {"hex": "4bb321", "type": "adsb_icao", "flight": "THY9RM  ", "r": "TC-LYA", "t": "B39M", "alt_baro": 5475, "alt_geom": 5800, "gs": 245.7, "ias": 254, "tas": 274, "mach": 0.42, "wd": 217, "ws": 30, "oat": 7, "tat": 17, "track": 221.87, "track_rate": -0.03, "roll": -0.18, "mag_heading": 215.51, "true_heading": 221.59, "baro_rate": 3072, "geom_rate": 2528, "squawk": "5342", "emergency": "none", "category": "A3", "nav_qnh": 1019.2, "nav_altitude_mcp": 11008, "nav_altitude_fms": 11008, "nav_heading": 215.86, "lat": 41.143706, "lon": 28.682868, "nic": 8, "rc": 186, "seen_pos": 0.07, "version": 2, "nic_baro": 1, "nac_p": 10, "nac_v": 2, "sil": 3, "sil_type": "perhour", "gva": 2, "sda": 2, "alert": 0, "spi": 0, "mlat": [], "tisb": [], "messages": 1481, "seen": 0.1, "rssi": -2.7, "dst": 16.726, "dir": 301.1}]}
"""#

    @Test func adsbLolAnswerDecodesLikeAdsbFi() throws {
        let settings = FlightSettings(center: Coordinates(latitude: 41.108792, longitude: 28.586988), radius: 25)
        let received = Date(timeIntervalSince1970: 1797877962.5)
        let flights = try ADSBClient.decode(Data(sample.utf8), settings: settings, receivedAt: received)
        #expect(flights.contains { $0.id == "4d23bb" })
    }

    @Test func sourcesBuildTheirOwnAddresses() {
        let fi = ADSBClient.Source.adsbFi.url(latitude: "41.000", longitude: "29.000", radius: 25).absoluteString
        let lol = ADSBClient.Source.adsbLol.url(latitude: "41.000", longitude: "29.000", radius: 25).absoluteString
        #expect(fi == "https://opendata.adsb.fi/api/v3/lat/41.000/lon/29.000/dist/25")
        #expect(lol == "https://api.adsb.lol/v2/point/41.000/29.000/25")
    }
}
