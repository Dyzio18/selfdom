# Dokument Analizy Wymagań (BRD / TRD) — Selfdom
**Wersja:** 1.1 (zredagowana) · **Status:** kanoniczny · **Powiązane:** `SELFDOM_IMPLEMENTATION_PLAN.md` (kontrakt portów i guardrails), `README.md`

---

## 1. Opis Biznesowy Projektu (Executive Summary)

**Selfdom** to modułowy ekosystem open-source (licencja **AGPL-3.0**) umożliwiający uruchomienie prywatnej, suwerennej chmury domowej i mikro-firmowej (*self-hosted*) w oparciu o architekturę kontenerową (Docker Compose).

Projekt rozwiązuje problem **uzależnienia od dostawców chmurowych (vendor lock-in)**, rosnących kosztów subskrypcji SaaS oraz **ryzyka utraty kontroli nad poufnymi danymi**, zapewniając pełną własność infrastruktury: plików, mediów, dokumentów oraz lokalnych instancji AI (LLM).

> **Zasada naczelna (z manifestu):** *Simplicity is a feature.* Jeden `compose.yaml`, jeden `.env`, zero magii.

---

## 2. Analiza Wymagań Biznesowych (BRD)

### 2.1. Cele Biznesowe

* **Suwerenność danych:** 100% przetwarzania na sprzęcie użytkownika; brak wysyłki danych do stron trzecich w konfiguracji domyślnej (patrz NFR-S4 — telemetria upstreamów jawnie wyłączana).
* **Redukcja kosztów operacyjnych:** ograniczenie lub eliminacja abonamentów typu Google One, iCloud, Spotify, ChatGPT Plus. *Uczciwa granica:* lokalne modele 7–8B nie zastępują w pełni modeli frontier — komunikacja projektu nie obiecuje parytetu jakości.
* **Kompletność ekosystemu:** pliki + media + dokumenty (OCR) + wyszukiwarka + lokalne LLM w jednym spójnym stacku.
* **Wyjmowalność (leave-ability):** wszystkie dane w otwartych formatach; pełna migracja = kopia jednego katalogu `${DATA_ROOT}`.

### 2.2. Grupa Docelowa (Persony)

* **Entuzjasta self-hosted / homelab** — chce gotowego, bezpiecznego zestawu bez składania stacku samodzielnie.
* **Freelancer / mikrofirma** — potrzebuje lokalnego przetwarzania dokumentów i wewnętrznego AI; self-hosting **wspiera** realizację wymagań RODO (dane nie opuszczają organizacji), ale **nie stanowi sam w sobie gwarancji zgodności** — odpowiedzialność za procesy pozostaje po stronie administratora danych.

### 2.3. Wskaźniki Sukcesu (KPI) — mierzalne

| KPI                                                            | Wartość docelowa                              | Metoda pomiaru                                  |
| -------------------------------------------------------------- | --------------------------------------------- | ----------------------------------------------- |
| Czas wdrożenia (clone → wszystkie usługi healthy)              | **< 10 min** (bez pobierania modelu LLM)      | `scripts/smoke-test.sh` na czystym Ubuntu 24.04 |
| Zużycie RAM w spoczynku (pełny stack, bez załadowanego modelu) | **< 3,5 GB**                                  | `docker stats --no-stream` po 10 min idle       |
| Zużycie RAM w spoczynku (profil bez AI)                        | **< 2 GB**                                    | j.w., `--profile core`                          |
| Odtwarzalność środowiska                                       | backup → restore na nowym hoście **< 30 min** | procedura `docs/BACKUP.md`                      |
| Adopcja (12 mies. od v0.1.0)                                   | 500★ GitHub, 10 kontrybutorów zewnętrznych    | GitHub Insights                                 |

---

## 3. Analiza Wymagań Technicznych (TRD)

### 3.1. Architektura Systemu (v0.1.0 — LAN-only)

```
            [ Użytkownik / Przeglądarka (sieć lokalna) ]
                              │  porty per usługa (kontrakt §3 planu)
                              ▼
   ┌──────────────────────────────────────────────────────────┐
   │                sieć: selfdom (bridge)                    │
   │  Homepage(8080) FileBrowser(8081) Jellyfin(8096)         │
   │  Navidrome(4533) Paperless(8000) SearXNG(8888)           │
   │  Open WebUI(3000)                                        │
   └───────────────┬──────────────────────────────────────────┘
                   │
   ┌───────────────▼──────────────────────────────────────────┐
   │        sieć: selfdom-internal (internal: true)           │
   │   paperless-db (Postgres) · paperless-redis · Ollama     │
   │   — ŻADEN port nie jest publikowany na hoście —          │
   └──────────────────────────────────────────────────────────┘
```

* **v0.1.0:** dostęp bezpośredni po portach w LAN; dostęp zdalny wyłącznie przez VPN (WireGuard/Tailscale — przewodnik w docs, poza stackiem).
* **v0.2 (roadmapa):** reverse proxy **Caddy** + automatyczny TLS + lokalny DNS. *Nginx usunięty z architektury v0.1 — sprzeczny z zakresem MVP i zasadą prostoty.*

### 3.2. Wymagania Funkcjonalne (FR)

| ID                         | Moduł          | Funkcjonalność                                                              | Komponent                                                                  |
| -------------------------- | -------------- | --------------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| FR-1                       | Pliki          | Przeglądanie, upload i udostępnianie plików w GUI; praca na `${MEDIA_ROOT}` | FileBrowser                                                                |
| FR-2                       | Media wideo    | Streaming filmów/seriali z własnej biblioteki, skan bibliotek               | Jellyfin                                                                   |
| FR-3                       | Muzyka         | Streaming kolekcji muzycznej (API Subsonic)                                 | Navidrome                                                                  |
| FR-4                       | Dokumenty      | Automatyczny ingest skanów z OCR, tagowanie, pełnotekstowe wyszukiwanie     | Paperless-ngx (+ Postgres, Redis)                                          |
| FR-5                       | Wyszukiwanie   | Prywatna meta-wyszukiwarka bez profilowania                                 | SearXNG                                                                    |
| FR-6                       | Lokalne AI     | Uruchamianie modeli LLM offline; czat w GUI                                 | Ollama + Open WebUI                                                        |
| FR-7                       | Punkt startowy | Dashboard z linkami i statusem wszystkich usług                             | Homepage                                                                   |
| FR-8                       | Operacje       | Backup i restore całego stanu jedną komendą                                 | `scripts/backup.sh` / `restore.sh`                                         |
| FR-9 *(opcjonalny profil)* | Zarządzanie    | GUI do kontenerów i zasobów                                                 | Portainer CE — **profil `management`, domyślnie wyłączony** (patrz NFR-S5) |

### 3.3. Wymagania Niefunkcjonalne (NFR)

**Wydajność**
* NFR-P1: Czas ładowania interfejsów webowych (TTFB, LAN, bez transkodowania i bez inferencji LLM): **< 500 ms**. *(Pierwotne „< 300 ms dla wszystkiego" nieegzekwowalne — start transkodowania Jellyfin czy OCR to sekundy z natury rzeczy.)*
* NFR-P2: Wszystkie usługi definiują `healthcheck`; stack osiąga stan healthy **< 5 min** od `compose up`.
* *(Usunięto: „narzut kontenerów na CPU < 5%" — niemierzalny i bez wartości decyzyjnej; narzut kontenerów jest pomijalny z definicji.)*

**Bezpieczeństwo**
* NFR-S1: Bazy danych, Redis i Ollama wyłącznie w sieci `internal: true`; zero publikacji ich portów na hoście.
* NFR-S2: Zero portów wystawionych do publicznego internetu; dostęp zdalny wyłącznie VPN.
* NFR-S3: Sekrety wyłącznie w `.env` (gitignored); repo zawiera tylko `.env.example` z placeholderami; CI skanuje gitleaks.
* NFR-S4: **Zero-telemetry weryfikowalne** — dla każdej usługi z telemetrią/update-checkiem upstream konfiguracja jawnie ją wyłącza i jest to udokumentowane (dotyczy m.in. Portainera, który ma telemetrię domyślnie włączoną).
* NFR-S5: Portainer (FR-9) montuje `docker.sock`, co daje uprawnienia równoważne root na hoście — dlatego jest **opcjonalnym profilem** z ostrzeżeniem w docs, nie częścią domyślnego stacku.

**Przenośność i dane**
* NFR-D1: Cała konfiguracja w jednym deklaratywnym `compose.yaml` (nazewnictwo Compose v2; nie `docker-compose.yml`).
* NFR-D2: Cały stan trwały pod `${DATA_ROOT}` (bind mounts); `docker compose down` nigdy nie niszczy danych.
* NFR-D3: Backup: RPO = od ostatniego uruchomienia `backup.sh` (zalecany cron dzienny); RTO < 30 min na nowym hoście.
* NFR-D4: Obrazy multi-arch: amd64 + arm64, wersje przypięte (zakaz `:latest`).

---

## 4. Minimalne Środowisko Uruchomieniowe (Hardware Baseline)

| Zasób   | Minimum (profil core, bez AI lub modele ≤1B)                                         | Rekomendowane (LLM 7–8B) |
| ------- | ------------------------------------------------------------------------------------ | ------------------------ |
| CPU     | x86-64 / ARM64, 2 rdzenie                                                            | 4+ rdzeni                |
| RAM     | **8 GB**                                                                             | **16 GB**                |
| Dysk    | SSD 64 GB (system + bazy) + HDD na media                                             | SSD NVMe 128 GB+         |
| OS      | Ubuntu Server 24.04 / Debian 12 (wspierane oficjalnie); Arch — wsparcie społeczności | j.w.                     |
| Runtime | Docker Engine ≥ 24 + Compose v2                                                      | j.w.                     |

*(Korekta względem v1.0: minimum obniżone z 16 GB do 8 GB — 16 GB jako twarde minimum odcinałoby Raspberry Pi 5 i typowe mini-PC, czyli rdzeń grupy docelowej; 16 GB pozostaje rekomendacją dla komfortowej pracy z modelami 7–8B.)*

---

## 5. Zakres wersji

|             | v0.1.0 (MVP)           | v0.2+ (roadmapa)                        |
| ----------- | ---------------------- | --------------------------------------- |
| Dostęp      | LAN + VPN (przewodnik) | Caddy + TLS + lokalny DNS               |
| Usługi      | FR-1…FR-8              | Immich, Vaultwarden, FreshRSS (profile) |
| Zarządzanie | CLI + Homepage         | Portainer jako profil `management`      |
| Backup      | tar + skrypty          | restic, szyfrowane backupy off-site     |

## 6. Ryzyka i decyzje otwarte

| Ryzyko / decyzja                                       | Mitygacja / status                                                          |
| ------------------------------------------------------ | --------------------------------------------------------------------------- |
| Portainer: wygoda vs. powierzchnia ataku (docker.sock) | ZDECYDOWANE: profil opcjonalny, ostrzeżenie w docs (NFR-S5)                 |
| Dryf wersji obrazów upstream                           | Guardrail G2/G10 planu: wersje przypinane i weryfikowane przy implementacji |
| Oczekiwanie parytetu z ChatGPT                         | Komunikacja: „prywatne AI do codziennych zadań", bez obietnic parytetu      |
| RAM na słabszych hostach                               | Profile Compose: `core` (bez AI) jako pierwszoklasowy tryb pracy            |