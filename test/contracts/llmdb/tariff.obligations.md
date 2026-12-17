---
modules:
  - LLMDB.Pricing
---

# Select one price band

## Purpose

A change of one input token can change the price for an entire request.

## Obligations

### llmdb.tariff.I1 — Select one band and apply each discount once

- **scope:** `LLMDB.Pricing.resolve/2`
- **must:** Use the inclusive upper bound of the short band. Charge all tokens at the selected rate. Apply a batch discount once. Reject missing context, overlapping bands and duplicate active discounts.
- **kind:** functional
- **status:** active
- **test:** [Contract test](../proofs/tariff_contract_test.exs)
