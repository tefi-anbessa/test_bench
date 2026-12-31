# Module expansion readiness

## Context

Building out the discipline modules and adding many more tagable models is
on hold until the issues that would affect every module are settled. Each
model generated before such an issue is resolved adds another place to fix
afterwards. This plan lists the open issues by how much their cost grows as
modules and models are added, and the order to tackle them.

Reviewed 2026-12-31 against all open issues. Seeds (#76) are excluded: they
wait until this work is done.

## Grows heavily with modules and models - settle first

1. **#23 / #24 - sub-module architecture.** Decided: modules are one level
   deep, and a sub-discipline becomes its own top-level module. The
   generators reject nested names. Done on branch `23-sub-modules-architecture`.
   #24 is superseded. This decision mattered first because class names are
   stored in the database (`tags.tagable_type`, paper_trail
   `versions.item_type`, polymorphic `_type` columns), so moving a model
   later means a data migration.
1. **#93 and #64 - reverse `has_many` in generators.** Discipline (and other
   non-project) nesting doesn't add the inverse association to the parent
   model, so every model generated before the fix needs it added by hand.
   Small generator fix.
1. **#91 - polymorphic references copied across projects.** No longer
   Cable-only: `Copyable.catalog_references_for` skips polymorphic
   associations (`app/models/concerns/copyable.rb`), and the generators now
   produce polymorphic fields (#39). Every new tagable with a polymorphic
   field will copy a reference to the source project's record without any
   error. Fix once in `Copyable` by nulling polymorphic references when the
   copy crosses a project or discipline boundary.
1. **#40 - labels.** Settle the `label` / `long_label` conventions in the
   generator templates before generating more models, so new models don't
   pick up the current inconsistencies.
1. **#26 - i18n getting unwieldy.** Every model adds keys to four locale
   files. Restructure (per-module files, i18n-tasks checks) while the
   number of files is still small.
1. **#100 - split up routes.** Every module adds routes. Splitting
   `config/routes.rb` per module is cheap now. Do it together with #26,
   since both are about per-module file layout.

## Grows moderately - depends on how it's built

- **#30 images / #7 comments (polymorphic).** If every model gets them,
  build the concern and a generator option before generating many models.
  If only some models get them, adding them later is fine.
- **#78 - extend export.** Fine if PDF and spreadsheet export works from
  each model's existing `export_row`. Grows only if each model needs its
  own group-by setup.
- **#22 / #37 - prettification and responsive views.** Fine if the fixes
  go into shared partials and CSS. If they change view templates, every
  model generated before then has to be redone. Check which kind of change
  is needed before generating many models.
- **#90 - conflict errors.** The raise sites are mostly in shared concerns
  (`NestedResourcesController`, `CopyableResource`), not generated code,
  so this grows only a little.

## Not GitHub issues, but also grow with models

- Rename the `activerecord.attributes.enums` locale keys to match the
  shared_enums constants. Gets bigger with every new enum.
- Translated sort and search for other translated database content (left
  over from #34). Gets bigger with every model that shows translated
  content.
- #65 (tooltip help for enum options) is deferred. If built inside
  `form_field`, it costs only the per-enum translations, not per-model work.

## Unaffected by the number of models

#101, #98, #92, #86, #83, #75, #74, #61, #58, #43, #42, #36, #20, #19, #18,
#119, and the module features #15, #14, #13, #12, #10. #58 (constants
loading) gains more keys that could clash as modules are added, but it is a
warning check, not per-model work.

## Order

1. #23 / #24 (done, pending merge).
1. #93 / #64, #91, #40 - small and mechanical.
1. #26 and #100 together.
1. Decide #30 / #7 and #22 / #37 scope before generating many models.
1. Then build out the modules, then seeds (#76).
