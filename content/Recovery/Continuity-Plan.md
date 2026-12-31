# Survival on a Stick Continuity Plan (non-sensitive pointers)

A checklist of what belongs **inside the encrypted vault** (`/Vault`, VeraCrypt),
what stays **outside** it, and where the off-drive copies live. **Do not put
actual secrets, passwords, serials, account numbers or personal details in this
file** &mdash; it lives on the drive in plain text. Details go in the vault and
in the operator's off-drive notes.

## 1. Inside the vault (`/Vault/SurvivalOnAStick-Vault.hc`)

Suggested document set (fill in and keep current):

| Category | Examples | Status (operator) |
|---|---|---|
| Identity | Passport/national ID scans, birth/marriage certificates, driver's licence, visas, immigration papers | [ ] |
| Property | Deeds, titles, lease/rental agreements, property tax records, mortgage papers | [ ] |
| Insurance | Home, health, vehicle, life, travel policies and claim contacts | [ ] |
| Medical | Summaries, medication list, allergies, vaccination records, prescriptions, recent results | [ ] |
| Finance | Bank/account statements, tax returns, pension details, insurance/utility account numbers | [ ] |
| Estate | Will, power of attorney, advance directive, key contacts | [ ] |
| Vehicle | Title/registration, insurance, service records | [ ] |
| Photos/scans | Household inventory photos + receipts for insurance claims | [ ] |
| Digital continuity | Password-manager database (KeePassXC `.kdbx`), 2FA recovery codes, software licence keys, device config backups | [ ] |
| Knowledge notes | Passwords hints/workflow notes (careful &mdash; avoid writing secrets in clear text), emergency plans | [ ] |

Also keep a copy of the *passphrase* somewhere off-drive and safe (memorised + sealed note at a trusted location).

## 2. Outside the vault (non-sensitive, on the drive)

| Item | Where | Notes |
|---|---|---|
| Restore runbook | `/Recovery/Restore-Runbook.md` (and printed copy) | Steps to use/verify/restore the drive |
| Checksums | `/MANIFEST.sha256` at the drive root | Verify files after any event; regenerate after updates |
| Off-drive header backup location | Operator's own notes (sealed/paper or password manager) | VeraCrypt volume header backup &mdash; needed if the header is damaged; keep it off the drive. How to use it: [Volume-Header-Restore.md](Volume-Header-Restore.md) |
| Emergency contacts (non-sensitive list) | Paper card in the drive case | Names/roles only; details stay in the vault/password manager |
| Printed quick-start pages | /Docs, /FieldOps, /Comms, /Power READMEs | Print a few while you have power |
| Off-drive backup reference | Operator notes | Where the second copy of the vault and its passphrase are kept |

## 3. Off-drive backups (fill in on paper/vault, not here)

| Item | Location | Last verified | Notes |
|---|---|---|---|
| VeraCrypt container copy | __________________ | __________ | Not the same drive as the original |
| VeraCrypt volume-header backup | __________________ | __________ | Required for header corruption recovery |
| Passphrase record | __________________ | __________ | Sealed / memorised / password manager |
| Important documents 2nd copy | __________________ | __________ | e.g. trusted relative, safe deposit box |
| KeePassXC `.kdbx` copy + master recovery | __________________ | __________ | Two-factor/emergency sheet in the vault |

## 4. Maintenance routine (quarterly, 30 minutes)

1. **Vault:** add new/renewed documents (IDs, insurances, medical, tax), update the medicine list
   (`/FieldOps/med-list-template.csv`), re-save the KeePassXC database.
2. **Backups:** copy the vault container + header backup off-drive; verify by test-mounting the off-drive copy.
   After a **passphrase change or container expansion** take a fresh header pair &mdash; the old one
   no longer matches (see [Volume-Header-Restore.md](Volume-Header-Restore.md)).
3. **Drive contents:** run `Update-SurvivalOnAStickAll.ps1 -CheckOnly` while online; apply security updates;
   refresh ZIMs/maps if changed; verify `MANIFEST.sha256` on the drive.
4. **Test restore:** open the vault, open one file; run a Kiwix ZIM; launch a portable app;
   confirm the maps viewer opens.
5. **Paper kit:** refresh printed runbook/quick-start/contacts; check first-aid supplies and batteries.

## 5. If the drive is lost or destroyed

1. Use the off-drive copies of the vault and important documents; the rest of the drive can be rebuilt
   from the Survival on a Stick repository (see `docs/payload.md` in the repo and `Restore-Runbook.md`).
2. Revoke/change credentials stored in the lost password database and 2FA recovery codes; notify banks/institutions
   if account details were on it.
3. Do not store the vault passphrase with the drive &mdash; losing both is a single-point failure.

## 6. Legal/administrative pointers (general, verify locally)

- Digital copies of deeds, IDs, insurance papers are usually accepted as supporting copies; originals
  remain important for many legal acts. Check local requirements.
- For cross-border travel, carry originals; encrypted copies are backup.
- In a disaster, your local emergency management agency and insurers may ask for proof of ownership &mdash;
  photos + receipts in the vault help. Keep records in a format (PDF/JPG) that opens on any PC.
- Medical summaries should include conditions, medicines and doses, allergies, recent procedures, blood type,
  and emergency contacts &mdash; usable by responders even without your own doctor.

*Original Survival on a Stick content, CC0-1.0. This is a planning aid, not legal or medical advice.*
