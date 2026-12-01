/**
 * Versões vigentes dos Termos de Uso e da Política de Privacidade no lado Deno.
 *
 * Os três lugares sobem juntos, com os mesmos valores:
 *  - este arquivo (convite: accept-patient-invitation);
 *  - public.current_legal_versions(), criada na migration
 *    20261201120000_legal_consents_first_login.sql (aceite no primeiro login);
 *    para mudar, uma migration nova;
 *  - mobile/lib/core/legal/legal_documents.dart (o que o app mostra e envia).
 */
export const CURRENT_LEGAL_VERSIONS = {
  terms: "2026-06-15",
  privacy: "2026-06-15",
} as const;
