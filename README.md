# pink_Pixel

Manifestations scientifiques — **Plateforme R6 de gestion des manifestations scientifiques** (prototype hackathon, interface en français).

## Architecture rapide

- **Application principale (`app/`)** : Flutter Web + Android (`flutter_riverpod`, `go_router`, `supabase_flutter`, `pdf` / `printing`, `mobile_scanner`).
- **Pages publiques statiques (`web-public/`)** : HTML/CSS/JS pur sans framework (`event.html`, `register.html`, `pay.html`, `verify.html`).
- **Backend (`supabase/`)** : PostgreSQL avec schémas séparés (`public` minimal, `private` inaccessible via API), RLS, triggers immuables, fonctions RPC `SECURITY DEFINER`, Storage privé (`submissions`) et Edge Functions (`signed-file-url`, `create-registration`, `mock-gateway`, `payment-webhook`).
- **Documentation technique (`docs/`)** :
  - Spécification OpenAPI : [`docs/openapi.yaml`](docs/openapi.yaml)
  - Diagramme ER : [`docs/er-diagram.md`](docs/er-diagram.md)
  - Script de démo 7 minutes : [`docs/DEMO-SCRIPT.md`](docs/DEMO-SCRIPT.md)

## Installation & lancement local (une commande)

Prérequis : Docker, Supabase CLI (`supabase`), Flutter SDK (`>= 3.38`), Git Bash (sur Windows).

```bash
# 1. Configurer l'environnement local
cp .env.example .env.local
# (Ajuster SUPABASE_URL / SUPABASE_ANON_KEY après `supabase status` si nécessaire)

# 2. Démarrer Supabase local, appliquer migrations + seed.sql, générer web-public/config.js
bash scripts/dev-up.sh

# 3. Lancer tous les contrôles (analyze, widget tests, pgTAP, audit secrets, rapport droits)
bash scripts/check.sh
```

Pour lancer l'application Flutter Web en mode démo :

```bash
cd app
flutter run -d chrome --dart-define-from-file=../.env.local
```

## Comptes de démonstration (`DemoR6!2026`)

Tous les comptes démo partagent le mot de passe unique **`DemoR6!2026`** :

| Rôle | Email | Périmètre |
| :--- | :--- | :--- |
| Organisateur (A2 / N4) | `directeur@demo.r6.test` | Laboratoire RIIMA (Univ A) |
| Validateur N2 (Doyen) | `doyen@demo.r6.test` | Faculté des Sciences (Univ A) |
| Validateur N3 (Rectorat) | `rectorat@demo.r6.test` | Global |
| Chef de département (N1) | `n1@demo.r6.test` | Département Informatique (Univ A) |
| Président comité (Chair M1) | `chair@demo.r6.test` | Université A |
| Évaluateur interne M2 | `reviewer2@demo.r6.test` | École Nationale Polytechnique B |
| Évaluateur interne M3 | `reviewer3@demo.r6.test` | Université C |
| Évaluateur interne M4 | `reviewer4@demo.r6.test` | Laboratoire Systèmes B |
| Évaluateur externe M5 | `reviewer5@demo.r6.test` | Université Externe D |
| Évaluateur externe M6 | `reviewer6@demo.r6.test` | Institut Externe E |
| Auteur externe (Inst D) | `auteur.ext@demo.r6.test` | Université Externe D |
| Auteur interne 1 (Inst A) | `auteur1@demo.r6.test` | Laboratoire RIIMA (Univ A) |
| Auteur interne 2 (Inst C) | `auteur2@demo.r6.test` | Université C |
| Accueil / Contrôle (ATS) | `ats@demo.r6.test` | Université A |

## Jeu de données & réinitialisation

- **`journee-ia-2026`** : manifestation déjà approuvée (N3), appel ouvert, inscriptions ouvertes, 4 thématiques, 6 membres du comité (dont 2 externes), 12 soumissions anonymisées réparties sur 3 institutions indépendantes (A, B, C), 30 inscriptions (présentateur `5 000 DA`, auditeur `3 000 DA`, étudiant `1 500 DA`).
- **`conf-sys-2026`** : brouillon prêt pour les étapes 1 à 3 en direct.
- Réinitialisation démo (organisateur uniquement, protégée par `demo_mode = 'true'`) : appel RPC `reset_demo()`.

## Déploiement hébergé (Supabase + Vercel + Android)

1. Lier et pousser les migrations vers le projet Supabase hébergé :
   ```bash
   supabase link --project-ref <PROJECT_REF>
   supabase db push
   supabase secrets set SERVICE_ROLE_KEY=... GATEWAY_HMAC_SECRET=... PUBLIC_BASE_URL=...
   supabase functions deploy signed-file-url create-registration mock-gateway payment-webhook --no-verify-jwt
   ```
2. Pour les déploiements Git sur Vercel, ajouter `SUPABASE_URL` et `SUPABASE_ANON_KEY` dans **Project Settings → Environment Variables** pour Preview et Production. `DEMO=true` active le panneau des comptes de démonstration; `PUBLIC_BASE_URL` est facultatif (Vercel le déduit de l'URL de déploiement). Ne jamais ajouter `SERVICE_ROLE_KEY` ou `GATEWAY_HMAC_SECRET` aux variables client Vercel; les conserver dans les secrets Supabase.
3. Construire le bundle web + pages publiques localement (Vercel utilise les variables d'environnement du projet et n'a pas besoin de `.env.local`) :
   ```bash
   bash scripts/build-web.sh .env.production
   ```
4. Téléverser le bundle déjà construit avec `vercel deploy dist --prod` (`vercel.json` inclut les en-têtes `Cache-Control`). Cette commande évite de relancer Flutter sur le builder distant Vercel.
5. Construire l'APK Android :
   ```bash
   bash scripts/build-apk.sh .env.production
   ```
