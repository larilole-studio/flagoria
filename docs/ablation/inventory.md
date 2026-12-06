# Baseline documentation inventory

[inventory.tsv](inventory.tsv) lists tracked Markdown, agent rules, and the
verification skill's tracked text artifact on the study baseline. Each row
gives the file size in bytes and groups numbered line spans by classification.
Markdown headings and blank lines are excluded from span counts. List items
and table rows count separately. A span can contain more than one sentence.

- R marks text tied to executable behavior, generated inventory, or tests.
  The initial deletion candidates have direct references in the deletion PR.
- E marks a format or requirement with a mechanical check or a concrete
  enforcement opportunity.
- J marks judgment, narrative, or a conservative retention candidate requiring
  further comparison against the implementation. The J counts include
  licenses, artwork provenance, and historical evidence for completeness.

The initial pass used structural parsing and targeted source review. It does
not establish that every J span is irreducible, or that every mixed span can
be deleted as a unit. No deletion follows automatically from this table.
