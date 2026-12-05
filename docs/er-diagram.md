# Diagramme Entité-Association — U.events

Schéma aligné sur les migrations `0001`–`0015` et les scripts complémentaires `0016`–`0017` (schémas `public` et `private`).

```mermaid
erDiagram
  institutions ||--o{ institutions : parent_id
  institutions ||--o{ events : institution_id
  institutions ||--o{ rooms : institution_id
  event_types ||--o{ events : event_type_id
  disciplines ||--o{ events : discipline_id

  events ||--o{ event_themes : event_id
  events ||--o{ event_media : event_id
  events ||--o{ event_people : event_id
  events ||--o{ event_validations : event_id
  events ||--o{ committee_members : event_id
  events ||--o{ review_criteria : event_id
  events ||--o{ registration_categories : event_id
  events ||--o{ submissions : event_id
  events ||--o{ registrations : event_id
  events |o--o{ room_bookings : event_id
  rooms ||--o{ room_bookings : room_id

  persons ||--o{ person_roles : person_id
  persons ||--o{ notifications : recipient_person_id
  persons ||--o{ audit_log : actor_person_id
  persons ||--o{ events : organizer_person_id
  persons ||--o{ event_validations : validator_person_id
  persons ||--o{ committee_members : person_id
  persons ||--o{ submission_authors : person_id
  persons ||--o{ registrations : person_id
  persons ||--o{ room_bookings : created_by

  event_themes |o--o{ submissions : theme_id
  submissions ||--o{ submission_authors : submission_id
  submissions ||--o{ submission_files : submission_id
  submissions ||--o{ review_assignments : submission_id
  committee_members ||--o{ review_assignments : member_id
  review_assignments ||--o| reviews : assignment_id

  registration_categories ||--o{ registrations : category_id
  registrations ||--o{ payment_attempts : registration_id
  payment_attempts ||--o{ gateway_events : attempt_id
  registrations ||--o{ generated_documents : registration_id
  generated_documents ||--o| generated_documents : replaced_by

  institutions {
    uuid id PK
    text code UK
    text name
    text_arr aliases
    uuid parent_id FK
    text kind "university|faculty|department|lab|external"
  }
  event_types {
    uuid id PK
    text code UK
    text name_fr
    text name_en
    text scope_fr
    text circuit_fr
    int min_delay_days
    boolean has_call_for_papers
    boolean requires_peer_review
    int default_reviewers_count
    boolean has_paid_registration
  }
  disciplines {
    uuid id PK
    text code UK
    text name_fr
    int sort_order
  }
  persons {
    uuid id PK "private schema"
    text full_name
    text email UK
    uuid auth_user_id UK
    uuid institution_id FK
    text avatar_url
  }
  person_roles {
    uuid id PK "private schema"
    uuid person_id FK
    text role "A2|A3|ATS|N1|N2|N3|N4|ADMIN"
    uuid institution_id FK
    timestamptz valid_from
    timestamptz valid_to
  }
  notifications {
    uuid id PK "private schema"
    uuid recipient_person_id FK
    text kind
    text title
    text outbox_status "queued|sent|failed|skipped"
    timestamptz read_at
  }
  audit_log {
    uuid id PK "private schema, append-only"
    uuid actor_person_id FK
    text action
    text entity_type
    uuid entity_id
    jsonb details
    timestamptz created_at
  }
  events {
    uuid id PK
    uuid event_type_id FK
    uuid organizer_person_id FK
    uuid institution_id FK
    uuid discipline_id FK
    text title_fr
    text title_en
    text slug UK
    text venue
    timestamptz starts_at
    timestamptz ends_at
    text format "presentiel|hybride|en_ligne"
    int max_in_person
    text cover_image_url
    text status "draft|submitted|n2_approved|approved|returned"
    text call_status "not_open|open|closed"
    text registration_status "not_open|open|closed"
    text phase "upcoming|ended"
    bigint planned_budget
    bigint allocated_budget
    text budget_code
    boolean is_sample
  }
  event_themes {
    uuid id PK
    uuid event_id FK
    text title
    int sort_order
  }
  event_media {
    uuid id PK
    uuid event_id FK
    text media_url
    text alt_text
    text credit
    int sort_order
  }
  event_people {
    uuid id PK
    uuid event_id FK
    text full_name
    text role_fr
    text affiliation
    int sort_order
  }
  event_validations {
    uuid id PK "private schema"
    uuid event_id FK
    uuid validator_person_id FK
    text level "N2|N3"
    text decision "approved|returned"
    text opinion
    text reason
    bigint allocated_amount
    text budget_code
  }
  committee_members {
    uuid id PK "private schema"
    uuid event_id FK
    uuid person_id FK
    uuid institution_id FK
    text full_name
    text email
    text role "chair|reviewer"
    boolean is_external
    timestamptz accepted_at
  }
  rooms {
    uuid id PK
    uuid institution_id FK
    text name
    int capacity
    text_arr equipment
    boolean is_mock_r13
    boolean active
  }
  room_bookings {
    uuid id PK
    uuid room_id FK
    uuid event_id FK
    uuid created_by FK
    text session_label
    timestamptz starts_at
    timestamptz ends_at
  }
  review_criteria {
    uuid id PK
    uuid event_id FK
    text label
    int weight
    int sort_order
  }
  submissions {
    uuid id PK "public schema, NO identity cols"
    uuid event_id FK
    uuid theme_id FK
    text number UK
    text title
    text_arr keywords
    text status
    text decision "accepted|rejected|minor_revision"
    timestamptz report_released_at
    int version
  }
  submission_authors {
    uuid id PK "private schema"
    uuid submission_id FK
    uuid person_id FK
    uuid submitter_person_id FK
    uuid institution_id FK
    text affiliation_text
    boolean affiliation_unknown
    boolean is_corresponding
  }
  submission_files {
    uuid id PK "private schema"
    uuid submission_id FK
    text kind "original|anonymized"
    text object_path UK
    timestamptz anon_verified_at
  }
  review_assignments {
    uuid id PK "private schema"
    uuid submission_id FK
    uuid member_id FK
    text status "assigned|submitted"
    timestamptz due_at
  }
  reviews {
    uuid id PK "private schema"
    uuid assignment_id FK,UK
    jsonb scores
    numeric overall_score
    text comment_to_authors
    text confidential_comment
  }
  registration_categories {
    uuid id PK
    uuid event_id FK
    text code
    text name_fr
    text name_en
    bigint price
    text currency
  }
  registrations {
    uuid id PK "private schema"
    uuid event_id FK
    uuid person_id FK
    uuid category_id FK
    bigint amount_due
    text status "pending_payment|paid|cancelled"
    text access_token_hash UK
    timestamptz checked_in_at
  }
  payment_attempts {
    uuid id PK "private schema"
    uuid registration_id FK
    text status "initiated|succeeded|failed|expired"
    bigint amount
    text provider
  }
  gateway_events {
    uuid id PK "private schema"
    text provider
    text external_event_id
    uuid attempt_id FK
    text processing_result
  }
  generated_documents {
    uuid id PK "private schema"
    uuid registration_id FK
    text type "receipt|badge|attestation"
    text verification_code UK
    timestamptz revoked_at
    uuid replaced_by FK
  }
```
