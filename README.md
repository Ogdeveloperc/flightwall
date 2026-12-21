# Flightwall

A macOS menu bar app that shows nearby aircraft on your desktop. Aircraft sit at their real positions with north up. Small Lucide planes turn to their heading, the dots ahead show where they are going and the trail behind shows their last measured positions.

## First run

Flightwall runs on macOS 14 or later. Building it needs Xcode 26 or later. On macOS 26 and later the control panel and the flight detail card use the system's Liquid Glass look. In this folder:

```sh
./scripts/download-airline-logos.py   # airline logos from Wikimedia Commons (optional)
./scripts/download-tails.sh           # tail-fin badges from Soaring Symbols (optional, needs npm)
./scripts/build-app.sh
open .build/Flightwall.app
```

Logos and tail badges are not in the repository, because the brands belong to their owners. The two scripts download them locally. If you skip them the app still works and airlines are shown without badges.

On first launch a short setup wizard asks for your location (search a place by name, type latitude and longitude, or use your Mac's location once), the radius (25 NM to start, up to 250 NM) and a few optional permissions. Nothing is saved and nothing runs until you press **Finish**. After that, aircraft appear below your windows. The plane icon in the menu bar controls the layer, the trail, refreshing, choosing another place and quitting. Press and hold an aircraft or its label for about half a second to open its detail card.

The layer runs on the main display. The centre of the screen is the chosen location, and the radius is scaled to the short side of the screen so aircraft stay on screen. Movement between measurements is animated from the previous position to the new one, so it shows with a short delay. Data collection stops while the display sleeps or the layer is off.

The detail card follows the aircraft you hold. Speed and altitude change when a new measurement arrives; distance follows the animated position. When the heading is known, `T` on the `Heading` line means true north and `M` magnetic north. Without a heading the ground track is shown as `Track`. The card shows the matching logo or the short airline code. The plane outline, the dots ahead and the trail use the same logo colour.

## Features

Every feature can be turned on or off in **Settings**, and appearance changes are previewed live there.

- **Location:** search places by name (Apple Maps), type coordinates, use your Mac's location once, or turn on live location so the area follows you. Named location profiles (home, office) switch with one click from the menu bar.
- **Desktop:** radar rings, airports and runways (OurAirports, public domain; off by default), trail, satellite map backdrop, aircraft size and opacity, colour by altitude, altitude shadow, night dimming, arrival line, hide while screen sharing.
- **Detail card:** airline logo and tail badge, route and airport names, flight phase, estimated arrival, Mach, IAS, target altitude, wind, outside temperature, squawk, military and helicopter badges, the flag of the airline's country. A row is not shown when its data is missing. Each row can be turned off in Settings > Card.
- **Notifications:** emergency squawk codes, a watchlist (aircraft type, airline, callsign prefix, optionally "passing overhead"), optional spoken announcements.
- **Menu bar:** aircraft count or the nearest aircraft's callsign, place search and profiles, nearby aircraft, copy an aircraft's card as an image, replay the last hour.
- **Shortcuts:** toggle the layer and show the nearest aircraft's card. Off by default. If the key combination you pick clashes with another app, that app's shortcut may stop working; pick another combination in Settings.
- **Extras:** a sightings diary (types and airlines you have seen, kept only on this Mac) and a daily summary notification.

## Privacy

Your coordinates (rounded to about 110 m) and radius are sent only to the flight data source in use. Place searches go to Apple. The diary, watchlist and profiles stay on this Mac. There are no accounts, tracking or analytics.

## Data sources

- [adsb.fi](https://adsb.fi/) provides nearby aircraft positions. [adsb.lol](https://www.adsb.lol/) (open data under ODbL) can be chosen in Settings; in "Automatic" mode Flightwall switches to adsb.lol when adsb.fi fails or rate-limits. Requests contain your coordinates and radius. The normal interval is about 15 seconds, about 5 seconds while a detail card is open, and rate-limit waits are respected. [Terms for personal use](https://github.com/adsbfi/opendata#terms)
- [ADSBdb](https://www.adsbdb.com/) looks up the usual route, airport names and the airline's country by callsign. Results are cached for 12 hours.
- [OurAirports](https://ourairports.com/data/) provides large and medium airports and their runways (public domain). The data is bundled and rebuilt with `scripts/build-airfields.py`.
- [Lucide Plane](https://lucide.dev/icons/plane) is used as the aircraft outline. Its licence notice is in [ThirdPartyNotices.txt](ThirdPartyNotices.txt) and inside the app bundle.
- [Planespotters](https://www.planespotters.net/) photos are requested only while a detail card is held. You enter the contact email Planespotters asks for (Settings > General). Leave it empty and no photos are requested; no email is built into the code.
- Airline logos are loaded locally from the Wikimedia Commons images listed in [ThirdPartyNotices.txt](ThirdPartyNotices.txt).

## Tests

```sh
swift test
```

To uninstall, quit from the menu and delete the `.app` bundle. To edit the source, open `Package.swift` in Xcode.

## Licence

The source code is under the [MIT](LICENSE) licence. Airline names, logos and tail images are trademarks of their owners and are not covered by this licence. The app is for personal use; follow the [adsb.fi terms](https://github.com/adsbfi/opendata#terms).

## Language

The interface follows the system language: English by default, Turkish when macOS is set to Turkish. The detail card uses aviation abbreviations in English (ALT, GS, V/S, HDG, TRK, SQK).
