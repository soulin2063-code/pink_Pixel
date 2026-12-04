# Diagramme Entité-Association (R6)

```mermaid
erDiagram
  institutions ||--o{ institutions : parent_id
  institutions ||--o{ events : institution_id
  event_types ||--o{ events : event_type_id
  events ||--o{ event_themes : event_id
  events ||--o{ event_validations : event_id
  events ||--o{ committee_members : event_id
  events ||--o{ review_criteria : event_id
  events ||--o{ registration_categories : event_id
  events ||--o{ submissions : event_id
  events ||--o{ registrations : event_id

  persons ||--o{ person_roles : person_id
  persons ||--o{ notifications : recipient_person_id
  persons ||--o{ audit_log : actor_person_id
  persons ||--o{ events : organizer_person_id
  persons ||--o{ committee_members : person_id
  persons ||--o{ submissions_authors : person_id
  persons ||--o{ registrations : person_id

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
    text kind
  }
  persons {
    uuid id PK "private schema"
    text full_name
    text email UK
    uuid auth_user_id UK
    uuid institution_id FK
  }
  person_roles {
    uuid id PK "private schema"
    uuid person_id FK
    text role
    uuid institution_id FK
  }
  events {
    uuid id PK
    uuid event_type_id FK
    uuid organizer_person_id FK
    uuid institution_id FK
    text slug UK
    text status "draft..approved"
    text call_status
    text registration_status
    text phase
    bigint allocated_budget
    text budget_code
  }
  submissions {
    uuid id PK "public schema, NO identity cols"
    uuid event_id FK
    uuid theme_id FK
    text number UK
    text title
    text status
    text decision
    timestamptz report_released_at
  }
  submission_authors {
    uuid id PK "private schema"
    uuid submission_id FK
    uuid person_id FK
    uuid institution_id FK
    text affiliation_text
    boolean affiliation_unknown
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
  }
  reviews {
    uuid id PK "private schema"
    uuid assignment_id FK UK
    jsonb scores
    numeric overall_score
    text comment_to_authors
    text confidential_comment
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
  }
```
