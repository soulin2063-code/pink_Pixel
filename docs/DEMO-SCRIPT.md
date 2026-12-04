# Script de démonstration R6 (7 minutes — Scénario obligatoire)

**Mot de passe partagé de tous les comptes `@demo.r6.test` :** `DemoR6!2026`  
Ouvrez de préférence des profils navigateur distincts déjà connectés, ou utilisez le sélecteur démo intégré.

---

## 0:00 – 1:15 | Étape 1 : Proposition & Comité (Directeur de labo + Membre externe)
- **Compte :** `directeur@demo.r6.test` (A2 / N4)
- **Clics :**
  1. Ouvrir **Mes manifestations** → **Nouvelle manifestation** (ou modifier le brouillon `conf-sys-2026`).
  2. Remplir titre, dates futures, budget (`180 000 DA`), thématiques → **Enregistrer le brouillon** puis **Soumettre**.
  3. Ouvrir **Comité** → ajouter `chair@demo.r6.test` (Président), `reviewer2`, `reviewer3`, puis `reviewer5@demo.r6.test` (**Membre externe**, Université Externe D).
  4. Ouvrir **Boîte démo** (`reviewer5@demo.r6.test`) → cliquer **Ouvrir l'invitation** → **Accepter**.
- **Phrase clé :** *« Les rôles comité sont strictement portés par la manifestation (jamais globaux), et le jeton d'invitation est haché et à usage unique. »*

---

## 1:15 – 2:30 | Étape 2 & 3 : Validation N2 (Retour) → Correction → N2 + N3 → Page publique
- **Comptes :** `doyen@demo.r6.test` (N2) → `directeur` → `doyen` → `rectorat@demo.r6.test` (N3)
- **Clics :**
  1. Avant N3 : ouvrir `/web-public/event.html?slug=conf-sys-2026` → **Manifestation introuvable**.
  2. En tant que **Doyen (N2)** : ouvrir le dossier → **Retourner** avec le motif *« Préciser la capacité de l'amphithéâtre »*.
  3. En tant que **Directeur** : voir le bandeau rouge de retour, corriger et re-soumettre → consulter la **Timeline**.
  4. **Doyen (N2)** clique **Approuver** → **Rectorat (N3)** saisit `180 000 DA` + code `BUD-2026-SYS` → **Approuver**.
  5. Dans **Pilotage** : cliquer **Ouvrir l'appel** et **Ouvrir les inscriptions**.
  6. Rafraîchir `/web-public/event.html?slug=conf-sys-2026` → la manifestation est maintenant publique !
- **Phrase clé :** *« Le garde-fou de publication est imposé par contrainte SQL et RLS : aucune page publique n'est visible avant la validation N3 et le code budgétaire, et le journal d'audit est immuable. »*

---

## 2:30 – 3:30 | Étape 4 : Soumission d'article (Auteur externe, Institution D)
- **Compte :** `auteur.ext@demo.r6.test` (Université Externe D)
- **Clics :**
  1. Ouvrir **Soumissions** → **Soumettre un article** sur `journee-ia-2026` (déjà préparée avec 4 thèmes, 6 membres, 12 articles et 30 inscrits).
  2. Saisir titre, résumé, mots-clés, affiliation *« Université Externe D »*, préparer PDF original + anonymisé → **Soumettre**.
  3. Noter le numéro séquentiel attribué (`journee-ia-2026-013`) et l'accusé dans **Notifications**.
- **Phrase clé :** *« La table `submissions` exposée ne contient aucune identité auteur, et les fichiers PDF sont placés sous des chemins aléatoires privés sans droit `list()`. »*

---

## 3:30 – 4:30 | Étape 5 & 6 : Anonymisation, Affectation anti-conflit, Évaluation double aveugle & Décision
- **Comptes :** `chair@demo.r6.test` → `reviewer2` & `reviewer3` → `chair` → `auteur.ext`
- **Clics :**
  1. **Chair** ouvre **Présidence** → clique **Confirmer l'anonymisation** sur le nouvel article → clique **Clôturer l'appel maintenant**.
  2. Vérifier l'affectation : l'évaluateur **M5 (Université Externe D)** a été automatiquement écarté, et deux évaluateurs non en conflit sont choisis à charge équilibrée.
  3. **Évaluateur (`reviewer2`)** ouvre **Évaluations** : aucun nom d'auteur visible ; ouvre le PDF anonymisé via **URL signée 60 s**, note les critères pondérés (aperçu temps réel), saisit commentaire public + confidentiel → **Soumettre**. Idem `reviewer3`.
  4. **Chair** clique **Décider** (`Accepté`) → **Publier le rapport**.
  5. **Auteur (`auteur.ext`)** consulte **Voir le rapport anonymisé** (`Évaluateur A / B`, sans commentaire confidentiel ni nom).
- **Phrase clé :** *« Le conflit d'intérêt remonte la hiérarchie jusqu'à l'institution racine, le double aveugle est garanti par PostgreSQL, et l'accès aux PDF passe par une vérification SQL + URL signée 60 secondes. »*

---

## 4:30 – 6:00 | Étape 7 : Inscription publique & Simulation de paiement idempotente
- **Acteur :** Visiteur public (sans connexion)
- **Clics :**
  1. Depuis `/web-public/event.html?slug=journee-ia-2026`, cliquer **S'inscrire** (`/web-public/register.html`).
  2. Changer de catégorie (Étudiant `1 500 DA` → Présentateur `5 000 DA`) : le montant est recalculé côté serveur. Soumettre.
  3. Sur `/web-public/pay.html`, cliquer d'abord **Échec** → observer le statut `En attente de paiement`.
  4. Cliquer **Réessayer le paiement** → cliquer **Succès** (même un double clic rapide ne crée qu'un seul reçu et un seul badge !).
  5. Ouvrir **Mon inscription** (`/#/registration?token=...`) → télécharger le **Reçu PDF** et le **Badge QR PDF**.
- **Phrase clé :** *« La passerelle signe chaque webhook en HMAC-SHA256 avec fenêtre temporelle de 5 minutes ; un verrou SQL + index unique garantit zéro doublon lors des relances ou doubles clics. »*

---

## 6:00 – 7:00 | Étape 8 : Accueil ATS, Clôture, Attestations & Vérification publique
- **Comptes :** `ats@demo.r6.test` → `directeur` → Visiteur public
- **Clics :**
  1. **ATS** ouvre **Contrôle accès**, saisit/scanne le code du badge QR → bannière verte **ACCÈS AUTORISÉ** ; re-scanner → **DÉJÀ ENREGISTRÉ**.
  2. **Directeur** ouvre **Pilotage** → clique **Clôturer la manifestation** → **Émettre les attestations** (seuls les participants pointés présents reçoivent une attestation).
  3. Télécharger l'**Attestation PDF** → ouvrir le lien QR `/web-public/verify.html?c=...` sur smartphone (360 px) : statut **ATTESTATION VALIDE** avec nom masqué (`T**** B*******`). Tester le code badge dans `verify.html` → **INVALIDE**.
- **Phrase clé :** *« Aucune attestation sans pointage ATS réel, et les codes badge/attestation sont strictement séparés et vérifiables publiquement sans fuite de données personnelles. »*
