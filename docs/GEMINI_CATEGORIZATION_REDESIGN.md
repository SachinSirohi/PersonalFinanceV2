# Gemini Prompt and Categorization Redesign

## Objectives

- Correct taxonomy ambiguity between:
  - Transaction mode (`UPI`, `POS`, `NEFT`, etc.)
  - Spending purpose (`Groceries`, `Rent`, `Travel`, etc.)
  - Spending class (`Need`, `Want`, `Luxury`, `Transfer`, `Unknown`)
- Improve extraction precision for POS and merchant-heavy narratives.

## Implemented Changes

### 1) Schema updates

- Added `kSpendingClasses` in:
  - `lib/utils/transaction_extraction_schema.dart`
- Extended output spec to include:
  - `spending_class` (required)

### 2) Prompt updates

- Updated prompt in:
  - `lib/utils/transaction_extraction.dart`
- Added explicit rules:
  - Mode vs attribute separation
  - Merchant extraction into `counterparty`
  - Transfer-specific class semantics
  - Needs/Wants/Luxury assignment guidance

### 3) Parser normalization safeguards

- Updated in:
  - `lib/screens/analysis_screen.dart`
- Added:
  - Category normalization/inference
  - Attribute normalization against allowed schema
  - Spending class normalization with transfer overrides

### 4) Persistence updates

- Added DB field:
  - `finance_transaction.spending_class` (migration v7)
- Updated model mapping in:
  - `lib/services/statements_database.dart`

## Classification Contract

- `category` = how transaction happened (mode/channel)
- `attribute` = what transaction was for (spending bucket)
- `spending_class` = budget behavior layer
- `counterparty` = merchant/payee/payer when identifiable

## POS and Statement Mapping Guidance

- POS narratives:
  - keep `category='POS'`
  - infer `attribute` by merchant/context
  - extract `counterparty` where possible
- Statement-native label mapping:
  - map unknown labels to nearest channel or `Other`
  - do not leak channel text into spending bucket semantics

## Remaining Enhancements

- Add confidence score per extracted transaction.
- Add "why classified" explanation field for review UI.
- Add correction-feedback loop to improve future categorization behavior.

## Validation Checklist

- A POS transaction should never become a spending bucket.
- Transfer-like rows should always map to spending class `Transfer`.
- Search/filter by spending buckets should align with budget and analytics screens.
