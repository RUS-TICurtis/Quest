---
name: universal-stack-selector
description: Evaluates project scope, offline requirements, data complexity, and target language/runtime to recommend optimal state management and local database solutions before writing code.
---

# Universal State Management & Local Database Selector

When triggered before coding a new app or unconfigured module, assess the project across **5 scope dimensions** and map them to the target language ecosystem.

---

## 1. Project Scope Assessment (Ask Before Deciding)

Clarify any unknown dimensions with concise multiple-choice questions:
1. **App Scale & Lifespan:** Prototype/MVP, Medium multi-feature app, or Long-lived large-scale product?
2. **Offline & Sync Requirements:** Online-only cache, Offline-capable (read/write queue), or Multi-device real-time sync / CRDT?
3. **Data Shape & Query Complexity:** Simple flags/tokens (Key-Value), Nested documents/objects, Relational tables with joins/indexes, or Vector/Full-text search?
4. **Concurrency & Performance Constraints:** Heavy background threads/isolates, low-RAM target devices, high-frequency reactive streams, or simple request/response?
5. **Target Platforms & Language:** Mobile (Flutter, React Native, Swift, Kotlin), Web (React, Vue, Svelte, Angular), Desktop (Electron, Tauri, Flutter), or CLI/Backend (Node/TS, Python, Rust, Go)?

---

## 2. State Management Decision Matrix (By Scope & Ecosystem)

Select the **simplest state solution that handles the project's reactivity and lifecycle needs** without over-engineering:

| Ecosystem | Small / Simple Scope | Medium / Reactive Scope | Complex / High-Concurrency / Offline-Sync Scope |
| :--- | :--- | :--- | :--- |
| **Flutter (Dart)** | `ValueNotifier` / `ChangeNotifier` | **Riverpod** (compile-safe, modular) or Provider | **Riverpod + AsyncNotifier/Streams** or **BLoC** (strict event-driven auditability) |
| **React / Next.js (TS)** | `useState` / `useReducer` + Context | **Zustand** (minimal boilerplate) + **TanStack Query** (server state) | **Redux Toolkit** or **Jotai/Signals** + **TanStack Query / ElectricSQL** |
| **Vue / Svelte (TS)** | Component state / Svelte runes | **Pinia** (Vue) / Svelte stores + TanStack Query | **Pinia + persisted/sync plugins** or XState (complex state machines) |
| **React Native (TS)** | Context / `useReducer` | **Zustand** + **TanStack Query** | **Legend-State** (fine-grained observable sync) or Redux Toolkit |
| **Native iOS (Swift)** | `@State` / `@Observable` (Observation) | **SwiftUI `@Observable` + Environment** | **The Composable Architecture (TCA)** or unidirectional Swift Concurrency actors |
| **Native Android (Kotlin)** | `remember` / `mutableStateOf` | **ViewModel + StateFlow / SharedFlow** | **MVI (Unidirectional Data Flow) + Coroutines Flow** |
| **Rust / Desktop (Tauri)** | Local struct state / channels | **Signals / Leptos / Dioxus stores** or frontend store via IPC | **Actor model (`tokio` channels) + event-sourced state** |

---

## 3. Local Database & Persistence Matrix (By Data Complexity)

Match storage strictly to data structure, query needs, and offline durability—never use a heavy relational DB for 5 settings keys, and never use Key-Value storage for relational queries:

| Data Complexity & Scope | Flutter (Dart) | Web (TS/JS) | React Native (TS) | Native iOS / Android | Desktop / Backend (Rust, Python, Go, Node) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Tiny Config / Tokens / Flags** | `shared_preferences` / `flutter_secure_storage` | `localStorage` / Cookies / Web Crypto | `react-native-mmkv` / Keychain | `UserDefaults` / Keychain (iOS); `DataStore` / EncryptedSharedPrefs (Android) | TOML/JSON config file / OS Keyring |
| **Fast Document / Object Cache** | **Isar** / **Hive CE** / Sembast | **IndexedDB** (`Dexie.js` or `idb`) | **MMKV** (fast KV) or **WatermelonDB** | Realm / CoreData | **RocksDB / sled / redb** (Rust) or **TinyDB / DiskCache** (Python) |
| **Relational / Reactive Queries / Offline Queue** | **Drift (SQLite)** (`sqlite3` + reactive streams) | **SQLite WASM** / **PGlite** / **Dexie.js** | **op-sqlite** / **WatermelonDB** / Expo SQLite | **GRDB.swift / SwiftData** (iOS); **Room (SQLite)** (Android) | **SQLite (`sqlx` / `rusqlite` / `aiosqlite` / `better-sqlite3`)** or **DuckDB** (analytics) |
| **Local-First Multi-Device Sync** | **Drift + PowerSync / ElectricSQL** | **RxDB / PGlite + ElectricSQL / Zero** | **PowerSync / WatermelonDB / Legend-State** | **SwiftData + CloudKit** / **PowerSync** | **SQLite + Litestream / PowerSync / CRDTs (Automerge/Yjs)** |

---

## 4. Required Recommendation Format

When presenting choices to the user before coding, always output:
1. **Scope Summary:** 2–3 bullets confirming scale, offline needs, and data shape.
2. **Primary Recommendation (State + Local DB):** Clear pick with **why it fits** and any resource/RAM/bundle trade-offs.
3. **Lightweight Alternative:** A simpler or lower-overhead fallback if scope shrinks.
4. **Confirmation Prompt:** Ask for a quick `"Approved"` (or preference override) before generating the initial scaffold and `ARCHITECTURE.md`.
