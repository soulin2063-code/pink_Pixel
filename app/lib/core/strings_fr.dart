class StringsFr {
  const StringsFr._();

  // Application
  static const String appTitle = 'R6 Manifestations Scientifiques';
  static const String appSubtitle = 'Plateforme universitaire de gestion des manifestations';
  static const String demoBadge = 'MODE DÉMO';

  // Common actions & states
  static const String retry = 'Réessayer';
  static const String save = 'Enregistrer';
  static const String saveDraft = 'Enregistrer le brouillon';
  static const String submit = 'Soumettre';
  static const String create = 'Nouvelle manifestation';
  static const String edit = 'Modifier';
  static const String openFile = 'Ouvrir le dossier';
  static const String cancel = 'Annuler';
  static const String close = 'Fermer';
  static const String confirm = 'Confirmer';
  static const String signOut = 'Déconnexion';
  static const String loading = 'Chargement en cours...';
  static const String emptyDefault = 'Aucune donnée à afficher.';
  static const String errorDefault = 'Une erreur est survenue.';
  static const String noRecords = 'Aucun élément trouvé.';
  static const String roleSwitcherLabel = 'Espace actif (UI)';
  static const String signedInAs = 'Connecté en tant que';
  static const String actions = 'Actions';

  // Auth & Login
  static const String loginTitle = 'Connexion à la plateforme R6';
  static const String loginSubtitle = 'Accédez à votre espace organisateur, validateur, comité, auteur ou ATS.';
  static const String emailLabel = 'Adresse e-mail';
  static const String emailHint = 'exemple@demo.r6.test';
  static const String passwordLabel = 'Mot de passe';
  static const String signInButton = 'Se connecter';
  static const String emailRequired = 'Veuillez saisir votre adresse e-mail.';
  static const String emailInvalid = 'Adresse e-mail invalide.';
  static const String passwordRequired = 'Veuillez saisir votre mot de passe.';
  static const String loginFailed = 'Échec de connexion. Vérifiez vos identifiants.';
  static const String demoPickerTitle = 'Comptes de démonstration';
  static const String demoPickerSubtitle = 'Connexion rapide (mot de passe partagé DemoR6!2026)';
  static const String demoUseAccount = 'Utiliser';
  static const String publicPortalTitle = 'Portail des manifestations scientifiques';
  static const String publicUpcomingHeading = 'Manifestations à venir / en cours';
  static const String publicPastHeading = 'Manifestations passées';
  static const String publicUpcomingEmpty = 'Aucune manifestation à venir publiée.';
  static const String publicPastEmpty = 'Aucune manifestation passée archivée.';
  static const String viewPublicPortal = 'Voir les manifestations publiques';

  // Navigation items
  static const String navHome = 'Accueil';
  static const String navEvents = 'Mes manifestations';
  static const String navValidations = 'Validations';
  static const String navCommittee = 'Comité';
  static const String navSubmissions = 'Soumissions';
  static const String navReviews = 'Évaluations';
  static const String navChair = 'Présidence';
  static const String navCheckin = 'Contrôle accès';
  static const String navNotifications = 'Notifications';
  static const String navDemoMailbox = 'Boîte démo';

  // Home & placeholders
  static const String homeWelcome = 'Tableau de bord';
  static const String homeRolesTitle = 'Vos rôles actifs (base de données)';
  static const String homeNoRoles = 'Aucun rôle institutionnel global (espace auteur / participant).';
  static const String moduleUnderConstruction = 'Ce module sera activé dans la prochaine étape.';
  static const String scopeGlobal = 'Portée globale (Rectorat)';

  // Events & Proposal Form (T1.2)
  static const String myEventsEmpty = 'Vous n\'avez encore proposé aucune manifestation.';
  static const String eventFormTitleNew = 'Proposer une manifestation';
  static const String eventFormTitleEdit = 'Modifier la proposition';
  static const String eventTypeLabel = 'Type de manifestation';
  static const String institutionLabel = 'Structure organisatrice';
  static const String titleFrLabel = 'Titre (français)';
  static const String titleEnLabel = 'Titre (anglais, optionnel)';
  static const String venueLabel = 'Lieu / Amphithéâtre';
  static const String objectivesLabel = 'Objectifs scientifiques';
  static const String startsAtLabel = 'Date et heure de début';
  static const String endsAtLabel = 'Date et heure de fin';
  static const String plannedBudgetLabel = 'Budget prévisionnel (DZD)';
  static const String reviewersCountLabel = 'Évaluateurs par article';
  static const String themesLabel = 'Thématiques (séparées par des virgules)';
  static const String validationTitleMin = 'Le titre doit contenir au moins 5 caractères.';
  static const String validationTypeRequired = 'Veuillez sélectionner un type.';
  static const String validationInstitutionRequired = 'Veuillez sélectionner une structure.';
  static const String validationVenueRequired = 'Le lieu est requis.';
  static const String validationObjectivesRequired = 'Les objectifs sont requis (5 car. min).';
  static const String validationBudgetPositive = 'Le budget doit être supérieur à 0 DA.';
  static const String validationStartFuture = 'La date de début doit être dans le futur.';
  static const String validationEndAfterStart = 'La fin doit être postérieure ou égale au début.';
  static const String draftSavedMessage = 'Brouillon enregistré.';
  static const String eventSubmittedTitle = 'Proposition soumise';
  static const String returnReasonBanner = 'Motif du retour :';

  // Validation N2/N3 (T1.3)
  static const String validationInboxEmpty = 'Aucun dossier en attente de validation.';
  static const String eventFileTitle = 'Dossier de manifestation';
  static const String timelineTitle = 'Historique et traçabilité';
  static const String decisionTitle = 'Décision de validation';
  static const String opinionLabel = 'Avis / Observations';
  static const String resourcesLabel = 'Moyens alloués (salles, matériel)';
  static const String allocatedBudgetLabel = 'Budget alloué (DZD)';
  static const String budgetCodeLabel = 'Code budgétaire';
  static const String returnReasonLabel = 'Motif de retour (10 caractères minimum)';
  static const String approveAction = 'Approuver';
  static const String returnAction = 'Retourner';
  static const String validationReturnReasonMin = 'Le motif doit contenir au moins 10 caractères.';
  static const String validationAllocatedRequired = 'Budget alloué (> 0) et code budgétaire requis.';
  static const String validationSavedMessage = 'Décision enregistrée.';

  // Committee, Invitations, Notifications (T1.4)
  static const String committeeEmpty = 'Aucun membre dans le comité pour le moment.';
  static const String addCommitteeMember = 'Ajouter un membre';
  static const String fullNameLabel = 'Nom complet';
  static const String roleLabel = 'Rôle';
  static const String roleChair = 'Président (Chair)';
  static const String roleReviewer = 'Évaluateur';
  static const String externalMemberLabel = 'Membre externe';
  static const String affiliationLabel = 'Affiliation';
  static const String inviteSentBadge = 'Invitation générée';
  static const String inviteAcceptedBadge = 'Acceptée';
  static const String inviteAcceptTitle = 'Accepter l\'invitation au comité';
  static const String inviteTokenLabel = 'Jeton d\'invitation';
  static const String inviteAcceptButton = 'Accepter et rejoindre l\'espace évaluateur';
  static const String inviteAcceptedSuccess = 'Invitation acceptée avec succès.';
  static const String notificationsEmpty = 'Aucune notification.';
  static const String markAsRead = 'Marquer comme lu';
  static const String demoMailboxEmpty = 'Aucun e-mail simulé dans la boîte de sortie.';
  static const String openInviteAction = 'Ouvrir l\'invitation';

  // Call & Submissions & Review & Chair (Stage 2)
  static const String callSettingsTitle = 'Paramètres de l\'appel à communications';
  static const String openCallAction = 'Ouvrir l\'appel';
  static const String closeCallNowAction = 'Clôturer l\'appel maintenant';
  static const String callDeadlineLabel = 'Date limite de soumission';
  static const String mySubmissionsEmpty = 'Vous n\'avez encore soumis aucun article.';
  static const String submitPaperAction = 'Soumettre un article';
  static const String paperTitleLabel = 'Titre de l\'article';
  static const String paperAbstractLabel = 'Résumé (20 caractères minimum)';
  static const String paperKeywordsLabel = 'Mots-clés (séparés par des virgules)';
  static const String paperThemeLabel = 'Thématique';
  static const String authorsSectionTitle = 'Auteurs et affiliations';
  static const String addAuthorAction = 'Ajouter un auteur';
  static const String attachOriginalPdf = 'Préparer & téléverser PDF original';
  static const String attachAnonymizedPdf = 'Préparer & téléverser PDF anonymisé';
  static const String pdfUploadedOk = 'PDF téléversé (chemin aléatoire sécurisé)';
  static const String viewReportAction = 'Voir le rapport anonymisé';
  static const String reviewerEmpty = 'Aucun article ne vous est assigné pour le moment.';
  static const String openAnonymizedPdf = 'Ouvrir PDF anonymisé (60s)';
  static const String submitReviewAction = 'Soumettre l\'évaluation';
  static const String commentToAuthorsLabel = 'Commentaire pour les auteurs';
  static const String confidentialCommentLabel = 'Commentaire confidentiel (comité uniquement)';
  static const String overallPreviewLabel = 'Note globale pondérée (aperçu)';
  static const String chairEmpty = 'Aucune soumission pour cette manifestation.';
  static const String confirmAnonAction = 'Confirmer l\'anonymisation';
  static const String confirmAllAnonAction = 'Tout confirmer';
  static const String sendRemindersAction = 'Envoyer des rappels';
  static const String manualAssignAction = 'Affecter manuellement';
  static const String decideAction = 'Décider';
  static const String releaseReportAction = 'Publier le rapport';

  // Stage 3 labels (registration / checkin / documents)
  static const String checkinTitle = 'Contrôle d\'accès (ATS)';
  static const String eventControlTitle = 'Pilotage & Inscriptions';
  static const String myRegistrationTitle = 'Mon inscription & Documents';
  static const String openRegistrationAction = 'Ouvrir les inscriptions';
  static const String endEventAction = 'Clôturer la manifestation';
  static const String issueAttestationsAction = 'Émettre les attestations';
  static const String openPublicPageAction = 'Ouvrir page publique';
  static const String openPublicRegisterAction = 'Ouvrir formulaire d\'inscription';
  static const String tokenInputLabel = 'Jeton personnel d\'inscription';
  static const String loadRegistrationAction = 'Afficher mon dossier';
  static const String downloadReceiptPdf = 'Télécharger le reçu (PDF)';
  static const String downloadBadgePdf = 'Télécharger le badge QR (PDF)';
  static const String downloadAttestationPdf = 'Télécharger l\'attestation QR (PDF)';
  static const String payOnlineAction = 'Procéder / Réessayer le paiement';
  static const String scanCodeHint = 'Code du badge QR';
  static const String validateScanAction = 'Valider le passage';
  static const String toggleCameraScan = 'Scanner avec la caméra';
  static const String cameraWebFallback =
      'Sur navigateur ou sans caméra, saisissez ou collez le code du badge ci-dessous.';
  static const String scanResultOk = 'ACCÈS AUTORISÉ — Présence enregistrée';
  static const String scanResultAlready = 'DÉJÀ ENREGISTRÉ — Badge déjà scanné';
  static const String scanResultNotPaid = 'REFUSÉ — Inscription non payée';
  static const String scanResultInvalid = 'INVALIDE — Code inconnu ou non-badge';
  static const String scanResultWrongEvent = 'MAUVAISE MANIFESTATION — Badge d\'un autre événement';

  // Status labels
  static const String statusDraft = 'Brouillon';
  static const String statusSubmitted = 'Soumis';
  static const String statusN2Approved = 'Validé N2 (Doyen)';
  static const String statusApproved = 'Approuvé N3 (Publié)';
  static const String statusReturned = 'Retourné pour correction';
  static const String statusUnderReview = 'En évaluation';
  static const String statusNeedsManual = 'Affectation manuelle requise';
  static const String statusAccepted = 'Accepté';
  static const String statusRejected = 'Refusé';
  static const String statusMinorRevision = 'Révision mineure';
  static const String statusPendingPayment = 'En attente de paiement';
  static const String statusPaid = 'Payé';
  static const String statusCancelled = 'Annulé';
  static const String statusOpen = 'Ouvert';
  static const String statusClosed = 'Fermé';
  static const String statusNotOpen = 'Non ouvert';
  static const String statusEnded = 'Terminé';
}
