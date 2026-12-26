# Multiplayer Guide
**Multiplayer is not playable yet.** `NetSession` only provides `host()`, `join(address)`, `leave()` and `is_authority()` over ENet (UDP 24565, 8 clients). A client returns to offline mode if the connection fails or the host disconnects. Clients cannot save or load the world and do not run their own clock. The smoke test covers only local host/join calls, not two connected devices.

| Mode | Design |
|---|---|
| Offline | the device is the authority; no network |
| LAN | one player hosts, others join by local IP; enable the Android INTERNET permission |
| Online | a headless dedicated server is the authority |

## Rules for future features
- Clients send requests; the host validates sender, distance, money and ownership.
- Replicate only nearby entities.
- World saves live on the host.

## Online cost
Online play needs a reachable server. ENet traffic often cannot pass home or mobile NAT. Self-hosting on your own machine can avoid fees but may not be possible behind carrier NAT. No paid service will be added without your approval. Public online play also needs encryption, authentication and moderation.
