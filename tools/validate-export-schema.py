#!/usr/bin/env python3
"""Checks docs/kartka-export-v1.schema.json with an independent validator.

Usage: validate-export-schema.py <schema.json> <sample-export.json>

1. The schema itself is a valid JSON Schema (draft 2020-12).
2. A sample written by the Swift exporter (one item of every kind, every
   field set) validates against it.
3. A few files that are wrong in form do not.
Exit status 0 only when all three hold.
"""
import json
import sys

import jsonschema

schema = json.load(open(sys.argv[1], encoding="utf-8"))
sample = json.load(open(sys.argv[2], encoding="utf-8"))
jsonschema.Draft202012Validator.check_schema(schema)
validator = jsonschema.Draft202012Validator(schema)

errors = list(validator.iter_errors(sample))
for error in errors:
    print("sample:", list(error.path), error.message[:200])


def one(item):
    return {"format": "kartka-export", "version": 1, "items": [item]}


must_fail = {
    "version 2": {"format": "kartka-export", "version": 2, "items": []},
    "other format": {"format": "something", "version": 1, "items": []},
    "no organization": one({"kind": "loyalty"}),
    "unknown kind": one({"kind": "x", "organization": "a"}),
    "card number as a number": one({"kind": "loyalty", "organization": "a", "cardNumber": 12}),
    "decimal with exponent": one({"kind": "giftCard", "organization": "a", "details": {"balance": "1e3"}}),
    "date not padded": one({"kind": "loyalty", "organization": "a", "expiresOn": "2027-1-5"}),
    "time without zone": one({"kind": "loyalty", "organization": "a", "createdAt": "2027-01-05T10:00:00"}),
    "unknown symbology": one({"kind": "loyalty", "organization": "a", "barcodes": [{"symbology": "ean"}]}),
    "reminder days as text": one({"kind": "loyalty", "organization": "a", "reminderDaysBefore": "14"}),
}
accepted = [name for name, document in must_fail.items() if not list(validator.iter_errors(document))]
for name in accepted:
    print("wrongly accepted:", name)

print(f"schema valid; sample items={len(sample['items'])} errors={len(errors)}; "
      f"must-fail accepted={len(accepted)} of {len(must_fail)}")
sys.exit(1 if errors or accepted else 0)
