# Nucleus Delivery for iPhone and iPad

The three apps of [Nucleus Delivery](https://nucleustech.app/lieferung), food delivery for Frankfurt am Main without commission: for guests, for restaurants and for drivers.

Each app shows our own page and adds what a page cannot do on an iPhone:

| App | What it adds |
|---|---|
| **Driver** | Location, ringing and turn by turn directions by voice with the phone in the pocket, only during a shift |
| **Restaurant** | Rings like an alarm clock until an order is answered, also in silent mode |
| **Guest** | Messages about the order, the way back from the payment page |

No advertising, no tracking, no code from third parties. The apps store no passwords: they use the sign in of the page.

## Building

```
brew install xcodegen
xcodegen --spec ios/project.yml
open ios/NucleusDelivery.xcodeproj
```

Debug builds talk to a server on the same Mac. `ios/stand-in/server.py` is a small stand-in with made-up people, made for the tests. The real server is not part of this repository.

## Rights

© 2026 Nucleus Tech UG (haftungsbeschränkt), Frankfurt am Main. The code is public so that it can be built and read. It is not free software: please ask before you use it for something else. The icons come from [Phosphor](https://phosphoricons.com) (MIT), the map data behind the directions from [OpenStreetMap](https://www.openstreetmap.org/copyright).
