The schema each version of the database really created, dumped from the code of
that version. `test/counter/schema_upgrade_test.dart` upgrades from every one.

Never edit an existing file: phones out there have it. For a schema change, bump
`schemaVersion`, add its step to `onUpgrade`, and run the test once: it fails and
prints the text of the new `v<N>.sql`.
