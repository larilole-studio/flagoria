Drive: drives/studio_checkout.gd
Source: Scripts/ui/studio_source_save.gd

# Save a studio draft to the checkout

Open Menu → Admin → Asset studio from a local desktop project. Select a sword
or an animated mob and edit its draft. Save to checkout validates and writes
the selected source resource and then reloads it. A draft can be explored
without changing active gameplay. A source change made outside the studio is
reported before the studio writes it.

- `test_studio_source_save_rejects_bad_draft` exercises the save API with
  invalid timing and confirms the existing resource is byte-for-byte unchanged.
- The displayed input drive increases a sword draft from 0.20 s to 0.21 s,
  saves it, and checks that the reloaded timeline uses 0.21 s and Git lists
  only the selected source. It captures `checkout-saved` and restores 0.20 s.
  It repeats the check for the slime's recovery timing and captures
  `checkout-mob-saved`.
  Time cost approximately 10 s.
