# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Fixed

- Validator setup (`make kosit-setup`, `make verapdf-setup`, `make mustang-setup`): a failed or broken download now
  stops the setup with an error naming the URL, instead of saving an HTTP error page as the jar or archive and
  failing later in the tests. Downloads retry transient errors (timeouts, 429, 5xx) up to 3 times, and every jar,
  zip and tar.gz is checked before it replaces an existing file (`scripts/download.sh`). Validator versions are
  unchanged. Contributor and CI tooling only; the npm package is not affected.

## [1.0.0] - 2026-11-30

### Changed

- **Breaking:** the minimum Node.js version is now 22.13.0 (`engines`: `>=22.13.0`); Node.js 20 is no longer
  supported (end of life since April 2026). CI tests Node.js 22.13.0, the latest 22 and the latest 24. See
  `docs/VERSIONING.md`: raising the minimum Node.js version is a breaking change, so it lands in v1.0.0.

## [0.6.0] - 2026-11-22

### Added

- `calculateLineNetAmount(quantity, unitPrice, allowancesCharges?)`, `calculateVatAmount(taxableAmount, rate)` and
  `sumAmounts(amounts)`, exported from `openinvoicexml`, `openinvoicexml/adapters` and `openinvoicexml/browser`:
  they share the engine's exact decimal arithmetic and rounding rules, so amounts computed with them stay
  consistent with the amount checks in `validateBusinessRules` (an invoice can still fail other rules, e.g. a
  missing identifier or an invalid VAT category). Invalid input (NaN, ±Infinity, a money amount with more than 2 decimals) returns `NaN`
  instead of being rounded silently. See `docs/API.md`, "Amount calculations".
- Fixtures 61–63: half-cent line amounts (30 × 0.0055 = 0.17, 3 × 1.005 = 3.02, 10 × 0.0055 = 0.06), a half-cent
  VAT amount (14.50 × 7 % = 1.015 → 1.02), and a positive-amount credit note (`381`) with the same lines at 19 % and
  7 %. They pass KoSIT (UBL `Invoice` / `CreditNote` and both CII profiles) and Mustang with zero errors. 0.5.0
  rejects 61 and 63 with `LINE_AMOUNT_ROUNDING`.

### Fixed

- Half-cent rounding: amounts were rounded with binary floating point (`Math.round(v * 100) / 100`), so exact
  halves could round the wrong way: 30 × 0.0055 = 0.165 gave 0.16 (now 0.17), 10 × 0.0055 = 0.055 gave 0.05
  (now 0.06), 1 × 1.005 gave 1.00 (now 1.01). All amount calculations and checks now use exact decimal arithmetic
  on native `BigInt` (`core/utils/decimal.ts`, no new dependency).
- False `LINE_AMOUNT_ROUNDING` errors at half cents: a correctly rounded line (e.g. 0.17 for 30 × 0.0055) was
  rejected because the float comparison saw `0.17 − 0.16 = 0.010000000000000009 > 0.01`.
- Zero-VAT categories (`Z`, `E`, `AE`, `K`, `G`, `O`): the VAT breakdown's taxable amount (BT-116) must now match
  the sum of its lines and document allowances/charges exactly (BR-Z-08, BR-E-08, BR-AE-08, BR-IC-08, BR-G-08,
  BR-O-08), and its VAT amount (BT-117) must be exactly 0 (BR-Z-09, BR-E-09, BR-AE-09, BR-IC-09, BR-G-09,
  BR-O-09). Before, the general 1-cent tolerance accepted e.g. a VAT amount of 0.01, which KoSIT rejects. They are
  reported as `VAT_TAXABLE_AMOUNT_MISMATCH` / `VAT_TAX_AMOUNT_ROUNDING` with the rule ID in the message.
- `prepaidAmount` (BT-113) with more than 2 decimals is now reported as `MONETARY_AMOUNT_DECIMAL_PRECISION`
  (BR-DEC-16) and blocks generation. Before, e.g. 7140.005 was written as 7140.01 without a message.
- Allowance and charge amounts (document level BT-92/BT-99, line level BT-136/BT-141) with more than 2 decimals
  are now reported as `MONETARY_AMOUNT_DECIMAL_PRECISION` (BR-DEC-01, BR-DEC-05, BR-DEC-24, BR-DEC-27) instead of
  being rounded silently.

### Changed

- Rounding is half away from zero (−0.165 → −0.17): credit-note lines now mirror invoice lines cent for cent.
- BT-131 now rounds quantity × unit price to 2 decimals before adding line charges and subtracting line
  allowances, consistent with the Peppol BIS Billing 3.0 calculation guidance (PEPPOL-EN16931-R120) for the
  currently supported model: price base quantity (BT-149) of 1 and fixed allowance/charge amounts.
- Document totals are checked exactly (BR-CO-13 to BR-CO-16); before, they had a 0.01 tolerance. A total that is
  one cent off is now reported (KoSIT rejects such an invoice anyway). BT-109 is checked against
  Σ BT-131 − document allowances + document charges (BR-CO-13) instead of Σ BT-116.
- The line amount check, and the taxable and VAT amount checks for category `S`, keep their 1-cent tolerance, now
  compared in whole cents. This is an OpenInvoiceXML validation policy, not a Peppol requirement. For line amounts,
  it is stricter than the €0.02 calculation slack in PEPPOL-EN16931-R120. BR-S-08 and BR-S-09 permit a wider
  tolerance for taxable and VAT amounts. Invoices already issued with the old floating-point result (e.g. 0.16
  instead of 0.17) still pass this engine's checks, but that does not guarantee acceptance by every external
  validator.
- XML amounts are written from the exact decimal value, never with an exponent or as `-0.00` (before, e.g.
  `1e+21` and `-0.00` for −0.004). Binary noise such as `0.30000000000000004` is still written as `0.30`.

## [0.5.0] - 2026-10-31

### Added

- Credit notes (`typeCode` `381`) with **positive amounts** now generate, in UBL and CII. The document type,
  not the sign, expresses the credit (Peppol BIS Billing 3.0 §5.6.1). Negative-amount credit notes still work.
  Fixtures 57–60 (full, partial, mixed VAT rates, and a positive credit note with a negative line) pass KoSIT
  (UBL `CreditNote` and CII) and Mustang.
- `CREDIT_NOTE_NEGATIVE_AMOUNT` (warning): a `381` with a negative amount due may be booked as a debit by a
  recipient. It never blocks generation.
- `CREDIT_NOTE_DUE_DATE_NOT_SERIALIZED` (warning): in UBL, a credit note's `dueDate` needs `paymentMeans` to be
  written. It concerns only the date; the XRechnung can still fail `BR-DE-1` without payment means.
- `docs/SUPPORTED_SCENARIOS.md` (and the German version) explain the credit-note sign convention, the UBL due
  date and the BT-20 limitation. `docs/LIMITATIONS.md` records that requiring `precedingInvoiceReference` is
  stricter than the standard (KoSIT and Mustang accept a `381` or `384` without it).

### Changed

- **Behavior change:** UBL credit notes now write `dueDate` to `cac:PaymentMeans/cbc:PaymentDueDate` (the Peppol
  BIS Billing 3.0 mapping for BT-9 on a credit note) when `paymentMeans` is set. Before, the date was dropped
  without a message. Invoices (`380`) and corrective invoices (`384`) are unchanged.
- **Behavior change:** a `381` with a positive amount due now needs `dueDate` (`CREDIT_NOTE_DUE_DATE_REQUIRED`,
  error). EN 16931 `BR-CO-25` asks for a due date or payment terms (BT-20); OpenInvoiceXML does not support
  payment terms yet, so `dueDate` is currently required. KoSIT already rejected the CII output without it.

### Fixed

- `toCii()` and `toFacturXPdf()` now throw a clear error for an unsupported profile (only `EN16931` and
  `XRECHNUNG` are accepted). Before, an invalid profile produced `<ram:ID>undefined</ram:ID>` and the
  problem only showed up later in validation.

### Removed

- **Breaking:** the error code `CREDIT_NOTE_POSITIVE_AMOUNT` and its `SUGGESTED_FIXES` entry are gone. A `381`
  with a positive amount due no longer fails; callers that matched on this code should handle
  `CREDIT_NOTE_NEGATIVE_AMOUNT` and `CREDIT_NOTE_DUE_DATE_REQUIRED` instead.

## [0.4.4] - 2026-10-15

### Added

- `openinvoicexml/browser` now exports `toCii()` and `generateCii()`: standalone CII XML in the browser, as an
  optional output next to the unchanged XRechnung UBL default (`generateInvoiceXml()`). The browser
  `generateCii()` runs the profile's business rules but not the JSON Schema check (AJV is Node-only); the Node
  `generateCii()` still runs both. `GenerateCiiResult` is now defined in `adapters/browser.ts` and re-exported
  from `adapters/generate-invoice.ts`; the public types are unchanged.

### Changed

- Hybrid and Factur-X PDFs now print "Seite N / total" at the bottom right of every page, including
  single-page invoices ("Seite 1 / 1"). `pageNumberLabel()` is exported from `adapters/hybrid-pdf.ts`
  for unit testing.

## [0.4.3] - 2026-10-09

### Added

- `openinvoicexml/browser` now exports `toHybridPdf()` and `toFacturXPdf()`: the existing PDF generators, running in
  the browser with no Node APIs. Fonts are fetched next to the module, or passed in with `options.fonts`. A test bundles
  the entry and runs both functions with Node-only globals removed.

### Changed

- Internal: the PDF layout moved from `adapters/hybrid-pdf.ts` to the browser-safe `adapters/hybrid-pdf-core.ts`;
  `hybrid-pdf.ts` keeps the Node API (`toHybridPdf`, `toFacturXPdf`, `extractEmbeddedXml`) unchanged. `@cantoo/pdf-lib`
  and `fontkit` are now on the browser entry's allowed-package list.

## [0.4.2] - 2026-10-03

### Added

- `Party.identifier` (BT-29 seller / BT-46 buyer, optional `schemeId`; BT-46 is optional and not part of BR-CO-26): schema, UBL
  (`cac:PartyIdentification`) and CII (`ram:ID`, or `ram:GlobalID` with a scheme) output.
- `validateBusinessRules()` checks BR-CO-26 (`SELLER_IDENTIFIER_REQUIRED`): the seller needs
  `identifier`, `legalId` or `vatId`. `taxRegistrationId` alone, a SEPA-scheme identifier or a
  whitespace-only value does not count.
- Fixtures 55 and 56 (freelancer without VAT ID, with a BT-29 seller identifier). Both pass KoSIT
  (UBL and both CII profiles) and Mustang (extracted UBL XML and both Factur-X profiles) with zero
  errors, which confirms the FeRD E13 convention (Steuernummer as both BT-32 and BT-29) is accepted.

### Changed

- **Behavior change:** invoices whose seller has none of BT-29/BT-30/BT-31 now fail
  `validateBusinessRules()` locally (previously only KoSIT/Mustang rejected them). The engine
  never copies the Steuernummer into BT-29 on its own. In particular, a seller with only a
  Steuernummer (`taxRegistrationId`, BT-32) now fails with `SELLER_IDENTIFIER_REQUIRED`; set
  `identifier` (BT-29), `legalId` or `vatId`. Using the Steuernummer as BT-29 is an accepted
  convention (FeRD E13), not a requirement.

## [0.4.1] - 2026-10-03

### Added

- `openinvoicexml/browser` entry point with `generateInvoiceXml()`: browser-safe XRechnung XML
  generation, no Node.js dependencies; `generateInvoiceXml()` is also exported from
  `openinvoicexml/adapters` (same function)
- `validateXmlExternally()`: checks XML with KoSIT and Mustang, reporting each validator
  separately (Node-only)
- `validateFileExternally()` / `detectInvoiceFormat()`: validate an existing XML or hybrid/
  Factur-X PDF invoice file with KoSIT, Mustang and veraPDF (Node-only)
- `runKosit()` reports the matched scenario; `runVeraPdf()` reports the applied profile and can
  auto-detect the PDF/A flavour
- CI validates the browser entry's exact output with KoSIT and Mustang
- `roundingAmount` (BT-114): optional, explicit payable adjustment (never applied automatically), written as `cbc:PayableRoundingAmount` (UBL)
  / `ram:RoundingAmount` (CII) and shown on the PDF; `duePayableAmount` is checked against
  `taxInclusiveAmount − prepaidAmount + roundingAmount` (BR-CO-16)
- Fixtures 51–54: high-precision unit price, rounding amount, fractional quantity, and both
  combined
- `validateInvoiceSchema()`: JSON Schema (structure) validation, returning the same issue shape as
  the business-rule validators
- Warning `ISSUE_DATE_IN_FUTURE` when the issue date (BT-2) is later than today (legal, but
  usually a typo)

### Changed

- Every `generate*()` function now validates the invoice's structure first; a malformed invoice
  returns `{ xml: null, issues }` (or the equivalent) instead of throwing a `TypeError`
- The JSON Schema now caps free-text and identifier fields with `maxLength` (500 characters for
  identifiers and references, 10000 for notes and long text)
- `ajv` and `ajv-formats` moved from `devDependencies` to `dependencies`; `dist/schemas` is now
  included in the published package

### Fixed

- `toXRechnung()` and `toCii()` now escape every interpolated value, including country, VAT
  category and type codes, dates and `currencyID` attributes, so XML metacharacters in them can no
  longer break the XML
- `generateInvoice({ validateExternally: true })` no longer leaves KoSIT reports in the temp dir
- `runMustang()` reports Mustang's `<exception>` entries as errors
- Unit prices (BT-146) with more than 2 decimals (e.g. `0.0055`) are no longer rejected, and are
  written to the XML and PDF unrounded instead of rounded to 2 decimals

## [0.4.0] - 2026-09-17

### Added

- Hybrid PDF/A-3b export (`toHybridPdf()`), veraPDF-validated
- CII XML adapter (`toCii()`) and genuine Factur-X/ZUGFeRD hybrid PDF (`toFacturXPdf()`) for the
  `EN16931`/`XRECHNUNG` profiles, cross-validated against KoSIT, veraPDF, and Mustang
- `generateInvoiceDocument(invoice, { format })`: one entry point for all four output formats
- Unified `ComplianceIssue` diagnostics across business-rules/KoSIT/veraPDF/Mustang, with
  suggested fixes for first-party rules; opt-in via `generateInvoice(invoice, { validateExternally: true })`
- BT-10 (buyer reference) enforced as mandatory under XRechnung
- Fixture library grown from 30 to 41, all validated with zero errors

### Fixed

- PDF line-item pagination across multiple pages; payment-info block rendering

### Profile compatibility

| Profile                    | Supported                                             |
| -------------------------- | ----------------------------------------------------- |
| XRECHNUNG                  | Yes                                                   |
| EN 16931                   | Yes                                                   |
| BASIC WL / BASIC / MINIMUM | No — partial-data profiles, see `docs/LIMITATIONS.md` |

See [`LIMITATIONS.md`](docs/LIMITATIONS.md) for detail.

### Supported XRechnung Business Terms

Only BT-11 (project reference), BT-17 (tender/lot reference), and BG-24 (additional supporting
documents) remain unmapped — see [`DATA-MODEL.md`](docs/DATA-MODEL.md) for the full table and
[`fixtures/README.md`](fixtures/README.md) for the complete fixture index.

## [0.3.0] - 2026-08-24

### Added

- Allowances and charges (BG-20/21 document-level, BG-27/28 line-level), with corrected line/
  document-total rounding formulas
- BT-12, BT-13, BT-25/BT-26, BT-113 in XRechnung XML
- §13b reverse-charge subcases (construction, scrap metal, security, cleaning, mobile devices,
  gas/electricity, intra-EU services, real estate, telecommunications), intra-EU supply, export,
  §19 small business, and outside-scope (category O) VAT rules
- Credit notes and corrective invoices, rendered as proper UBL document types
- Fixture library grown from 6 to 30, each validated via KoSIT with zero errors

### Supported XRechnung Business Terms

Only BT-11 (project reference), BT-17 (tender/lot reference), and BG-24 (additional supporting
documents) remain unmapped — see [`DATA-MODEL.md`](docs/DATA-MODEL.md) for the full table and
[`fixtures/README.md`](fixtures/README.md) for the complete fixture index.

## [0.2.0] - 2026-07-20

### Added

- XRechnung UBL 2.1 XML generation (`toXRechnung`) validated locally via the official KoSIT
  validator (`runKosit`) — zero error-severity findings across all 6 current fixtures
- Structured VAT rule enforcement (`validateBusinessRules`): VAT category/rate consistency
  (category `S` restricted to Germany's 19%/7% standard/reduced rates), [§13b][ustg-13b] UStG reverse-charge
  buyer-VAT-ID requirement, exemption-reason requirements, and EN 16931 rounding/decimal-precision
  rules across line items, VAT breakdowns, and document-level totals
- `generateInvoice()` pipeline composing business-rule validation with XML generation — returns
  `{ xml: null, issues }` instead of producing XML for any invoice with an error-severity issue
- `docs/API.md`: usage reference for `generateInvoice`, `toXRechnung`, the `ValidationIssue`
  error-code contract, and `runKosit`
- CI (`.github/workflows/ci.yml`): `lint` + `typecheck` + `test` (including the full KoSIT-backed
  fixture regression) on every push/PR to `main`

### Changed

- `adapters/xrechnung.ts` refactored into a field-mapping step (`adapters/xrechnung-mapping.ts`,
  independently tested) and a serialization step, so BT-to-field resolution and UBL markup
  generation can be reasoned about and tested separately. Output is unchanged — verified
  byte-identical against the pre-refactor XML for all 6 fixtures.

### Supported XRechnung Business Terms

See [`DATA-MODEL.md`](docs/DATA-MODEL.md) for the full BT ↔ internal-field ↔ UBL-element table. In
summary: all core document-level (BG-2), seller/buyer (BG-4/BG-7), VAT breakdown (BG-23),
document totals (BG-22), payment means (BG-16), and invoice line (BG-25) terms are mapped and
emitted. The following are explicitly **deferred to Phase 3** (`docs/DATA-MODEL.md`'s "Not yet
mapped" section):

- BT-11 (project reference), BT-12 (contract reference), BT-13 (purchase order reference),
  BT-17 (tender/lot reference)
- BT-25 / BT-26 (preceding invoice reference — needed for credit notes/corrections)
- BG-24 (additional supporting documents)
- BG-20 / BG-21 (document-level allowances/charges), BG-27 / BG-28 (line-level allowances/charges)
- BT-113 (prepaid amount)

Legal scenarios beyond the current 6 fixtures ([§19][ustg-19] small business, [§13b][ustg-13b] subcases beyond the
single reverse-charge check above, intra-EU supply, export, credit notes, down payments) remain
Phase 3 scope — see [`LIMITATIONS.md`](docs/LIMITATIONS.md).

## [0.1.0] - 2026-06-28

### Added

- Core invoice schema and internal `Invoice` type
- JSON Schema validation via AJV (zero runtime dependencies)
- Business rule validators for XRechnung compliance
- XRechnung XML adapter
- Fixture suite covering standard invoice categories
- Architecture, Contributing, and Limitations documentation

[ustg-13b]: https://www.gesetze-im-internet.de/ustg_1980/__13b.html
[ustg-19]: https://www.gesetze-im-internet.de/ustg_1980/__19.html
