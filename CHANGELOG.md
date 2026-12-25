# Changelog

All notable changes to the eikogram-pdf gem will be documented in this file.

## [Unreleased]

### Added

* `Eikogram::Pdf::Context` and `Eikogram::Pdf.context`: the Context
  architecture for Ractor safety. Global read-only content (the Adobe Glyph
  List, the configuration defaults, the published registry tables) is built
  once, deep-frozen and shared with every Ractor; everything mutable — the
  logger, the text shaper, registry tables, memo caches, per-class field
  metadata — is per Ractor. A whole parse or write now runs inside a worker
  Ractor; documented in `docs/USAGE.md`.
* `Eikogram::Pdf::Content::ColorSpace.registry` replaces the mutable
  `REGISTRY` constant, which a worker Ractor could neither read nor extend.
* `Task::FontInventory` lists a parsed document's fonts as embedded or
  referenced, with `font_program` and page usage; documented in
  `docs/USAGE.md`.
* `Task::ColorSpaceInventory` and `Task::XObjectInventory` list the colour
  spaces and Image/Form XObjects reachable from page resources, and
  `eikogram-pdf resources INPUT` prints them; documented in `docs/USAGE.md`.
* `Content::Processor` handles `Do`: a Form XObject's content runs in place
  with its `/Matrix` concatenated onto the CTM, the clip intersected with its
  `/BBox` and its own `/Resources` (else the parent's), then the state is
  restored. A `/Group /S /Transparency` form is bracketed by the new
  `begin_transparency_group` / `end_transparency_group` hooks
  (`TransparencyGroup` carries `/I`, `/K`, `/CS`); an Image XObject goes to
  the new `draw_image` hook. A missing or unreadable XObject records an
  `XObjectUnavailable` warning. Nesting past `"content.max_form_depth"`
  (default 32) or a form that invokes itself raises
  `Eikogram::Pdf::FormRecursionError` with the form's `oid` and `gen`.

* `Content::Processor` applies `gs`: the named ExtGState's entries (`CA`,
  `ca`, `BM`, `SMask`, `LW`, `LC`, `LJ`, `ML`, `D`, `AIS`, `TK`, `Font`) merge
  into `graphics_state`; a missing or unreadable one records
  `ExtGStateUnavailable`.
* `Content::Processor` resolves `sh` from the page resources and calls the
  new `draw_shading(shading, graphics_state)` hook with a typed
  `ShadingType1`–`ShadingType7`; a missing or unreadable shading records
  `ShadingUnavailable`. `paint_shading(name)` remains the operator entry point.
* `Content::Processor` handles `Do`: images go to `draw_image`, and Form
  XObjects are drawn in place (`/Matrix`, `/BBox`, `/Resources`), with
  `begin_transparency_group` / `end_transparency_group` hooks for
  `/Group /S /Transparency` forms (`TransparencyGroup`). A missing or
  unreadable XObject records `XObjectUnavailable`; a self-invoking or too deeply
  nested form raises `FormRecursionError`. Documented in `docs/USAGE.md`.

### Fixed

* Class-level state no longer raises `Ractor::IsolationError` in worker
  Ractors: registries (`Content::Operator`, `Filter`, `Color::ColorSpace`,
  `Destination::Fit`, `Action`, `Annotation`, `Encryption::SecurityHandler`,
  `Model::Type`, the action and annotation subtype maps,
  `Arlington::Predicate::Functions`, `Model::Cos::Dictionary.type_map`), the
  loader chains (`ImageLoader`, `Document::Fonts`), the Arlington definition
  cache, the encoding reverse tables and `Layout::TextShaper.implementation`
  all live in the context.
* Byte constants built with `.b` (`PdfConstants`, `Cos::NameEncoding`,
  `Cos::StringEncoding`) are frozen, so they are shareable across Ractors.
* The deep Ractor audit (#178): the built-in conformance profiles
  (`Conformance::PdfA`, `PdfX`, `PdfVT`, `Pades`, `PdfUA`, `PdfUA2Deep`,
  `PdfUATaggingDeep`, `PdfA4Deep`, `Pdf2AF`, `TaggedPdf`, `Ltv`) are built
  with `Conformance::RuleSet.build`, which makes them shareable global
  read-only rule sets, so a worker Ractor can list the profiles and validate
  against them; the layout, font, content-processing, encryption and
  comparison tables (`Layout::Style::PRESETS`, `PageStyle::PAGE_SIZES`,
  `ListBox::MARKERS`, `RomanNumeral::MAPPINGS`, `Hyphenation::PATTERNS_EN`,
  `Font::Encoding::StandardEncoding`, `FontLoader::VariantFromName::BASE_MAP`,
  `FontResolver::DEFAULT_SEARCH_PATHS`, `Content::Processor::EXTGSTATE_SCALARS`,
  `Encryption::V4_AESV2_FILTERS`, `Compare::Report::EMPTY_DIFF`,
  `Color::DefaultProfile::SRGB_SIGNATURE`) are `Ractor.make_shareable`; the
  `Document::Metadata`, `Document::Info` and `Layout::Style` accessors are
  plain methods (a `define_method` closure cannot be called from a worker
  Ractor).
* Serialize finite floats as plain decimal PDF numbers, preserving their
  values without exponent notation in coordinates, transforms and curve
  controls.
* `Font::GlyphList` reads the shipped Adobe Glyph List correctly (#184): the
  format detector took every all-hex value for a codepoint, so the twelve
  single-letter glyph names resolved to control characters (`B` → U+000B,
  `A` → U+000A) and the digit names to control characters too (`eight` →
  U+0008). Only Adobe's canonical four-to-six-digit codepoint fields are
  parsed as codepoints now; a literal value is taken verbatim after the
  semicolon, so the whitespace and semicolon glyphs (`space`, `controlLF`,
  `controlCR`, `controlHT`, `controlFF`, `controlVT`, `semicolon`) are in
  the table instead of being dropped.

## [0.8.11] — 2026-08-31

### Added

* **Outline reading** — `Document::Outline#each` / `#to_a` walk an
  existing outline depth-first (preorder), yielding typed
  `Model::Type::OutlineItem` objects (title, count, destination,
  bold/italic flags); `#empty?` for outline-less documents.
  `OutlineItem#title` decodes via the shared TextString seam.

## [0.8.10] — 2026-08-31

### Added

* **Text-string decoding at every semantic accessor** — the shared
  `Model::Cos::TextString.decode` seam now serves
  `Annotation#contents`/`#name`, the `FormField` accessors, the
  `Form` facade (`find`/`field_names`/`get_value`), and
  `Document::Metadata#read_field`. UTF-16BE+BOM and
  PDFDocEncoding bytes read back as UTF-8; non-strings pass through.

## [0.8.9] — 2026-08-31

### Fixed

* `Document::Metadata#read_field` relabelled string bytes with
  `force_encoding("UTF-8")`, which never converts — UTF-16 titles
  read back as garbage. Info values are text strings (s7.9.2.2) and
  now decode properly.

## [0.8.8] — 2026-08-31

### Added

* **Read-path decryption** — `ObjectReader#load_oid` decrypts
  strings and stream payloads with the per-object key (s7.6.1) as
  objects enter the Model, via a memoized
  `Document::Encryption#reader_handler` that verifies the configured
  password and raises `EncryptionError` when it does not verify.
  Round trips now close at 256/128/40-bit.

### Fixed

* `pad_password` sliced the pad string at the password length
  instead of its head (Algorithm 3.2), so handler-derived keys
  diverged from `PasswordVerification`'s.
* Algorithm 3.5 existed twice with different RC4 round sets
  (writer 0..18, verifier 19..1; the spec runs 1..19 ascending);
  one implementation now serves both, and R2 verification compares
  instead of returning true unconditionally.
* V4 /Encrypt dicts declared no `CF`/`StmF`/`StrF`, but absent
  filters default to Identity (s7.6.3.2 Table 21) — conforming
  readers saw AES ciphertext as cleartext. V4 now declares AESV2.
* The cipher is chosen from the resolved CFM (AESV2/V2/Identity),
  direction-aware (`encrypt_string`/`encrypt_stream` + decrypt
  twins), instead of `V >= 4` always meaning AES.
* AES helpers hard-coded aes-128-cbc and truncated 32-byte V5 object
  keys to 16 bytes; the cipher now follows the key size.
* Cross-reference streams are never encrypted; the writer now skips
  them alongside the /Encrypt dictionary.

**Compatibility:** 128-bit files written by 0.8.7 will not decrypt
under 0.8.8 (they were non-interoperable outside eikogram-pdf); re-encrypt.

## [0.8.7] — 2026-08-30

### Fixed

* **Silent plaintext writes** — the Writer's encrypter construction
  rescued `StandardError` to `{}`, so any handler failure (wrong
  password, unsupported filter) wrote encrypted documents as
  plaintext. Behind that rescue: calls to a nonexistent
  `verify_user_password` and keyword-args construction where the
  handler takes a positional trailer hash. A wrong password now
  raises `EncryptionError`.

### Changed

* `Writer.serializer_for(document)` is the single Serializer factory
  (compression + encrypter); `Linearization::Writer` shares it
  instead of a bare serializer that emitted encrypted documents
  unencrypted.
* `serialize_indirect` encrypts dictionary strings with the
  per-object key (s7.6.1), not just stream payloads; the /Encrypt
  dictionary stays cleartext.
* Linearized trailers carry /Encrypt and /ID; the hint stream no
  longer claims a fictitious `/Type /XRef`.
* Dead autoloads for nonexistent `Revision`/`Revisions` removed;
  `DigitalSignature.handler_for` resolves handler classes lazily.

## [0.8.6] — 2026-08-30

### Fixed

* **Canvas `concat` with a block emitted `SaveGraphicsState` in its
  `ensure` instead of `Restore`** — every block-form
  translate/scale/rotate left an unbalanced `q` on the graphics
  state stack. The block form now scopes the matrix inside
  `save_graphics_state`; `with_transparency` reuses the same seam;
  the draw_image trio folds onto one `invoke_xobject`.

### Added

* `Eikogram::Pdf::PdfVersion.compare` / `.at_least?` (extracted from
  byte-identical private copies in Writer and Conformance::PdfX).
* `Document#each_indirect_of(klass)` — type-filtered object
  iteration, Enumerator when blockless; 15 mechanical call sites
  migrated.

## [0.8.5] — 2026-08-29

### Changed

* Document/Font seams deepened: `Document#resolve` (dereference),
  `Model::Object#ref`, `Pages#attach_resource`,
  `Document::Fonts::Subsetting`, shared `Eikogram::Pdf::Font::Sfnt` module
  (sfnt directory parsing/rebuild with real checksums) used by both
  the TrueType and CFF subsetters.

### Fixed

* TrueType subsetting regression: `rubocop -A` had rewritten
  `sorted.each do |_tag, data|` on an Array to `each_value`,
  silently falling back to the full font (773KB instead of 205KB).

## [0.8.4] — 2026-08-29

### Changed

* `Model::Type::NameMap` concern extracted from 17 hand-duplicated
  resource-map classes (symbol-or-string `[]`, normalizing `add`,
  `names`, `each_entry`).

## [0.8.3] — 2026-08-28

### Added

* PDF/A generation section in the executable USAGE cookbook
  (`spec/eikogram/pdf/usage_doc_spec.rb` runs every snippet).

## [0.8.2] — 2026-08-28

### Added

* veraPDF round-trip sweep over the fixture corpus.

## [0.8.1] — 2026-08-27

### Added

* veraPDF cross-check integration (local `rake verapdf` + macOS CI
  job) with PDF/A conformance fixes: trailer /ID, explicit page
  /Resources, parseable XMP.

## [0.8.0] — 2026-08-27

### Added

* **veraPDF cross-check** — `Eikogram::Pdf::Task::VeraPdfCrossCheck` runs the
  veraPDF binary and parses the XML report (flavour map, per-failure
  clause/message/context); `rake verapdf` checks PDF/A compliance
  locally (`brew install verapdf`), and a macOS CI job runs it on
  every push/PR.
* **`Document#enable_pdf_a!(part:, conformance:)`** — GTS_PDFA1
  OutputIntent with the embedded sRGB ICC profile, pdfaid XMP
  identification, Title, and the right PDF version (2.0 for part 4).
* XMP `Packet#pdfa_id=` / `pdfa_part` / `pdfa_conformance`.
* `rexml` as a runtime dependency.

### Fixed

* **Trailer /ID** (ISO 32000-1 s14.4): deterministic fingerprint now
  emitted in classic and xref-stream trailers.
* **PDF/A 6.2.2**: pages carry an explicit /Resources copied from
  the tree root at write time (inherited-only fails validation).
* **XMP parseability**: the pdfaid namespace was emitted after
  rdf:Description's closed tag, producing invalid XML.
* **/Widths units** (6.2.11.5.1): hmtx advances scale into the
  1000-unit glyph space; unitsPerEm != 1000 fonts previously wrote
  raw units.
* **TrueType subsetting end-to-end**: the subsetter was unreachable
  (missing autoload) and broken once reached — Encoding::BINARY
  namespace bug, each_value on an Array, Head method called on raw
  bytes, and a stub .notdef-only cmap. It now takes codepoints,
  resolves gids via the font cmap, and emits a real format-4 cmap;
  the subset stream replaces the add-time stream in place instead
  of orphaning the full font.

Result: a PDF/A-2b document embedding Arial Unicode (23MB) passes
veraPDF with a <1MB subset and the text round-trips.

## [Unreleased]

### Added — Parity batches 4-9

* **TODO 103 Hyphenation** — Knuth-Liang `Eikogram::Pdf::Layout::Hyphenation`
  with curated English patterns in `data/eikogram/pdf/layout/hyphenation_en.txt`.
* **TODO 116 PDF/X-6** — `Eikogram::Pdf::Conformance::PdfX#X6` ISO 15930-11
  profile.
* **TODO 117 PDF/VT** — `Eikogram::Pdf::Conformance::PdfVT` (VT-1, VT-2)
  ISO 16612-2 profiles.
* **TODO 118 Multi-revision traversal** — `Document#each_revision`
  walks the `/Prev` chain yielding `(revision_index, xref, trailer)`.
* **TODO 119 Table cell spans** — `TableBox.cell(box, colspan:,
  rowspan:)`, hash-form cells, span-aware layout.
* **TODO 120 Multi-page table** — `MultiPageTableBox` splits a table
  across pages with header-row repeat.
* **TODO 122 Bidi** — `Eikogram::Pdf::Layout::Bidi` paragraph-level UAX #9
  reordering; `TextLayouter` reorders Hebrew/Arabic for visual order.
* **TODO 128 Linearization-aware reader** —
  `Source::LinearizationReader.detect(io)` parses the first indirect
  object's dict for `/Linearized`.
* **TODO 129 Type3 font loader** — `Eikogram::Pdf::FontLoader::Type3` with
  glyph procedures + encoding.
* **TODO 131 Inline images (write)** — `Canvas#inline_image(dict:,
  data:)` plus `Operator::{BeginInlineImage, EndInlineImage}`.
* **TODO 133 Custom canvas primitives** — `polyline`, `polygon`,
  `arc`, `circle`, `ellipse`, `rounded_rectangle`, `dash=`.
* **TODO 135 PDF thumbnail generation** — `Eikogram::Pdf::Task::Thumbnail`
  builds `/Thumb` image XObjects on every page.
* **TODO 136 PDF/A preflight deep** — `PREFLIGHT_DEEP` rule set on
  PdfA (JavaScript, PostScript XObjects, encryption, embedded-file
  bans for A-1/A-2/A-4).
* **TODO 137 PDF/UA tagging deep** — list/LI/LBody, Table/TR,
  TH/Scope structural checks.
* **TODO 138 Tagged PDF validation** —
  `Eikogram::Pdf::Conformance::TaggedPdf` baseline structural rule set.
* **TODO 140 PDF 2.0 AF validation** —
  `Eikogram::Pdf::Conformance::Pdf2AF` App Note 002 validator.
* **TODO 104 Default ICC profile** — `Color::DefaultProfile` emits a
  usable sRGB v4 ICC profile with desc/wtpt/rXYZ/gXYZ/bXYZ/rTRC/
  gTRC/bTRC tags and a real MD5 Profile ID.
* **TODO 139 ICC profile validation** —
  `Eikogram::Pdf::Color::ICCValidator` checks signature, version, device
  class, color space per ICC.1:2022 §7.
* **TODO 108 Image downsampling** —
  `Eikogram::Pdf::Image::Downsampler` + `Task::Optimize#downsample_images!`
  for FlateDecode 8-bpc non-palette images.
* **TODO 130 Color-key masking** — `ImageLoader::PNG` parses tRNS and
  emits `/Mask` color-key array.
* **TODO 131 Inline images (read)** — `Content::Parser` recognises
  the BI/ID/EI sequence and yields an `InlineImage` invocation.
* **TODO 132 Page-piece dict** —
  `Eikogram::Pdf::Model::Type::PagePieceInfo` per s14.5.
* **TODO 134 Tagged PDF alt-text API** — `Document::Structure`
  facade for `/Alt`, `/ActualText`, `/Lang`.
* **Layout** — cluster-aware default `TextShaper`, real AFM-based
  `FontFallback`, `PolygonFrame` with proper inscribed-rectangle
  scan, `MultiCellTextLayout`, `JustificationKashidas`.
* **Encryption** — `StandardSecurityHandler.for_v5` write-side
  AES-256 R6 handler (file key + `/U`/`/O`/`/UE`/`/OE`/`/Perms`),
  `V5Writer` PKCS#5 algorithms, `PublicKeySecurityHandler` with
  real CMS EnvelopedData construction via `OpenSSL::PKCS7`.
* **Signatures** — `Eikogram::Pdf::Conformance::Pades` (B-B, B-T, B-LT,
  B-LTA profiles), `Eikogram::Pdf::Conformance::Ltv` long-term validation,
  `Eikogram::Pdf::Conformance::PdfA4Deep`, `PdfUA2Deep`,
  `DigitalSignature::TimestampClient` (RFC 3161 TSA over HTTPS).
* **Images** — `ImageLoader::TIFF` decodes uncompressed RGB/gray;
  `ImageLoader::GIF` does full GIF-spec LZW decode with palette.
* **Source** — extended `Eikogram::Pdf::Source::Recovery` with
  trailer-reference recovery, hybrid-xref detection,
  object-stream rebuild.
* **Tasks** — `Eikogram::Pdf::Task::RegenerateAppearances` walks widget
  annotations and rebuilds `/AP /N` via `Appearance::Generator`.

### Fixed

* Stream deduplication in `Task::Optimize` (was a stub).
* `Writer#write_xref_stream` now emits a free entry for every gap
  in the oid space (was misaligning the reader).
* `Document::Form#flatten!` now stamps field appearances into page
  content via `/Do` (was a stub).
* Issue #63: PostScript name extraction for `/BaseFont`.
* Issue #64: `Resources#empty?` handles Hash, Array, Cos::Dictionary,
  PdfArray.

### Changed

* Release workflow switched to emf2svg-ruby pattern: direct OIDC
  trusted publishing via `rubygems/configure-rubygems-credentials@main`
  + plain `gem push`. Bump job commits version.rb and tags `vX.Y.Z`.
* Removed all `instance_variable_set/get`, `send` to private
  methods, `respond_to?` for type checks.

## [0.7.46] — 2026-08-26

### Added

* `Eikogram::Pdf::Font::CFF` (TN5176): INDEX parse/serialize, DICT operand
  parsing, File parser (charset formats 0/1/2, CharStrings, Private
  DICT + Local Subrs), and a safe subsetter. `subset_otf` rebuilds
  the OTF table directory around the subsetted 'CFF ' table;
  embedded OTFs now ship as smaller /FontFile3 /OpenType streams.

### Fixed

* **Resources attached to the Catalog** — Fonts, Shadings, and
  Images put /Resources on the Catalog, a key PDF does not define;
  every written page carried unresolvable resources for viewers.
  All three now attach to the page-tree root (inherited, s7.7.3.2),
  and pages no longer seed an overriding empty /Resources dict.
* **Subsetting was dead code** — `subset_fonts!` was never invoked,
  so embedded fonts (TrueType and OTF) always shipped in full.
  `Document#write` now runs it (config `writer.subset_fonts`), fed
  by per-font codepoint usage recorded by `Canvas#text`.

## [0.7.45] — 2026-08-26

### Added

* CHANGELOG entries for 0.7.40-0.7.44; verified README usage
  section; current CLAUDE.md status (was still describing 0.1.0).

## [0.7.44] — 2026-08-26

### Added

* Top-level `Eikogram::Pdf.open(path)` / `Eikogram::Pdf.parse(bytes_or_io)` module
  functions.
* `Document#encrypt!` / `#decrypt!` delegates;
  `ExtractText.call_single_page(page)`.
* `Canvas#rectangle(point:, width:, height:)` and
  `Canvas#line(from:, to:)` keyword forms alongside positional.
* Executable cookbook spec (`usage_doc_spec.rb`): every docs/USAGE.md
  snippet runs against temp files.

### Fixed

* **Oid allocation on parsed documents** started at 1 regardless of
  the xref, so mutating a reopened PDF overwrote existing objects —
  `Task::Merge` dropped the target's original pages (1+2 -> 2).
  Allocation now seeds past max(xref oid, trailer /Size).

## [0.7.43] — 2026-08-26

### Added

* `Content::InlineImage` value object for BI/ID/EI sequences:
  geometry accessors, s8.9.7 abbreviation expansion (color spaces
  and filter names), components/expected_decoded_size, and
  `decoded_data` applying the filter pipeline on demand.

### Fixed

* operators/inline_image.rb called `register` inside `class << self`
  (receiver = the singleton class) — never legitimately executable;
  moved to class-body level.
* operators.rb autoloaded `:InlineImage` from a file defining
  `Operator::BeginInlineImage` (namespace mismatch); correct
  BeginInlineImage/EndInlineImage autoloads now live in operator.rb.

## [0.7.42] — 2026-08-25

### Fixed

* Packing-size spec no longer skips: rebuilt with 60 small
  annotations so object-stream packing wins decisively (~6.5KB ->
  ~1.4KB). Suite is now 0 failures, 0 pending.

## [0.7.41] — 2026-08-25

### Added

* Arlington conformance fixture walk is real: all 12 Annex H
  fixtures validate through the typed field validator with zero
  violations (previously a pending stub).

### Fixed

* `PageTreeNodeRoot` shadows the inherited required `/Parent` (the
  root TSV omits the key; the root must not carry a parent).
* `Dictionary.each_field` honors field shadowing: a subclass field
  with the same name fully replaces the inherited one.

## [0.7.40] — 2026-08-25

### Added

* CHANGELOG backfill for 0.7.1 through 0.7.39 (29 releases
  reconstructed from tag history).

## [0.7.39] — 2026-08-24

### Added

* `DestOutputProfile` dictionary — the TSV that
  `DestOutputProfileRef` (an indirect-reference model) points at.
  Completes Arlington TSV mapping: **612 of 614** non-alias TSVs
  covered.

## [0.7.38] — 2026-08-24

### Added

* Parity batch 36 — the final 31 TSVs: EncryptedPayload, Permissions,
  FDDict, StreamDict, DictionaryOf{Dictionaries,Functions},
  LinearizationParameterDict, FixedPrint, FloatingWindowParameters,
  FontFileType1, Mac, MicrosoftWindowsLaunchParam,
  MinimumBitDepth/MinimumScreenSize, NavNode, Navigator, PaperMetaData,
  SlideShow, Solidities, SourceInformation, SpectralData, ViewParams,
  DPMMetadataStream, Data; BeadFirst, ThreeDViewAddEntries,
  MovieActivation, AppearancePrinterMarkDict, OptContentUsage;
  mappings for CMapStream and ExDataProjection.

### Fixed

* Local/CI rubocop drift — lockfile now pins rubocop 1.90.0 (the
  `~> 1.75` constraint let CI install newer rubocop than local);
  converted single-statement disable/enable pairs to `disable-next`.

## [0.7.37] — 2026-08-24

### Added

* Parity batch 35 — 18 TSVs: CertSeedValue, SubjectDN, DocTimeStamp,
  TimeStampDict, AuthCode, LegalAttestation, VRIMap,
  SignatureBuildPropDict mapping; AFEmbeddedFileParameter/AFFileSpecEF
  (App Note 002); Target/TargetEmbedded (GoToE); DevExtensions family +
  Extensions container; GTS_ProcStepsGroup; AAPL_ST.

## [0.7.36] — 2026-08-24

### Added

* Parity batch 34 — 17 TSVs: geospatial family
  (Geographic/ProjectedCoordinateSystem, PointData, Projection,
  NumberFormat), OPI 1.3/2.0 proxy dicts, RichMedia params/sizing,
  RoleMap/RoleMapNS/ClassMap/StyleDict, StructureAttributesDict,
  StructureReference.

## [0.7.35] — 2026-08-24

### Added

* Parity batch 33 — 16 TSVs: PostScript/passthrough/PrinterMark/
  TrapNet form XObjects, stencil ImageMask, soft-mask image,
  XObjectMap; FontFile3 subtype split (Type1C/CIDFontType0C/OpenType);
  FontDescriptor TrueType/Type3 variants; SoftMaskAlpha/Luminosity,
  GraphicsStateParameterMap, GroupAttributes.

## [0.7.34] — 2026-08-24

### Added

* Parity batch 32 — media/rendition family complete (15 TSVs):
  RenditionMedia/Selector, RenditionMH/BE, MediaClipData mapping +
  MHBE, MediaClipSection(+MHBE), MediaDuration, MediaPermissions,
  MediaPlayParameters(+MH/BE), MediaScreenParametersMHBE.

## [0.7.33] — 2026-08-23

### Added

* Parity batch 31 — 20 TSVs: the six `/DecodeParms` dictionaries
  (Flate with predictor defaults, LZW EarlyChange, DCT color
  transform, CCITT group classification, JBIG2 globals, Crypt) and
  14 simple array types (gamma/whitepoint/trailer-ID/visibility-
  expression/related-files/RichMedia-command/UR-transform/universal).

### Fixed

* Name-typed Arlington defaults now materialize as Symbols.

## [0.7.32] — 2026-08-23

### Added

* Parity batch 30 — Requirements handler family (28 TSVs, s7.9.2):
  `RequirementsHandler` base + 27 per-feature subclasses.

## [0.7.31] — 2026-08-23

### Added

* Parity batch 29 — 18 TSVs: form-field family (Field, Choice,
  Text, Sig + Checkbox/Push/RadioButton), FileSpecEF/RF,
  EmbeddedFileParameter, MarkedContentReference, ObjectReference,
  Namespace (with its previously missing autoload), SoftwareIdentifier,
  Transition, ExData3DMarkup/MarkupGeo, PrinterMarkSubDict.

## [0.7.30] — 2026-08-23

### Added

* Parity batch 28 — 13 TSVs: ViewerPreferences, MarkInfo, IconFit,
  PagePiece, URI, URLAlias, URTransformParameters, DeviceN family,
  Separation, Measure→MeasureRL, new GeospatialMeasure.

### Fixed

* DeviceN/Separation accessors realigned with their TSV keys.

## [0.7.29] — 2026-08-23

### Added

* Parity batch 27 — 19 TSVs: shading family (ShadingCommon module,
  all seven ShadingTypes with stream-backed meshes, ShadingMap),
  PatternMap, OptContentUser/Zoom, OC configuration + usage dicts.

## [0.7.28] — 2026-08-23

### Added

* Parity batch 26 — 24 TSVs: font family (FontFile/2, CID fonts and
  descriptors, MultipleMaster, Encoding, ToUnicodeCMap,
  CIDFontDescriptorMetrics) and the full signature family (s12.8).

### Fixed

* `Signature#has_byte_range?` accepts field-wrapped PdfArray values.

## [0.7.27] — 2026-08-23

### Added

* Parity batch 25 — 27 TSVs mapped 1:1: functions (Type 0/2/3/4),
  halftones (1/5/6/10/16), RichMedia family, media offsets/players/
  criteria.

## [0.7.26] — 2026-08-23

### Added

* Parity batch 24 — color-space family (~20 TSVs): array-form
  color spaces (CalGray/CalRGB/Lab/Device*/ICCBased/Indexed/
  Separation/DeviceN/Pattern), BlackpointArray, ColorSpaceMap,
  ColorantsDict, BoxStyle; mappings for Cal/ICC/BoxColorInfo/
  PageLabel/LabRangeArray.

### Fixed

* Arlington default values are now type-converted (integers, floats,
  booleans, arrays) instead of raw TSV strings.

## [0.7.25] — 2026-08-20

### Added

* Parity batch 23 — destination family (11 TSVs): Destination base
  with fit predicates, XYZ/Fit/FitH/FitR + structure variants,
  DestinationDict, DestsMap; CryptFilter family mappings.
* `Cos::ArlingtonBacked` — shared TSV binding extracted so
  `PdfArray` subclasses gain positional `element_field` typing
  alongside Dictionary's field merging.

## [0.7.24] — 2026-08-19

### Added

* Parity batch 22 — Collection/Portfolio family complete (9 TSVs):
  CollectionColors, CollectionFolder, CollectionSplit,
  CollectionSubitem plus mappings on the five existing classes.

## [0.7.23] — 2026-08-18

### Added

* Parity batch 21 — ActionGoToE, three AddAction dictionaries
  (form-field/screen/widget trigger sets), ThreeD/Movie/Projection/
  TrapNetwork annotations; AppearanceTrapNet mapping fix.

## [0.7.22] — 2026-08-18

### Added

* Critical feature parity spec (27 examples) + `docs/USAGE.md`
  cookbook + `docs/SEMVER.md` policy.

## [0.7.21] — 2026-08-17

### Added

* Batch 20 — AddActionPageObject, BorderStyle; mappings for
  BorderEffect, CIDSystemInfo, WidgetAnnotation, Movie, SoundObject.

## [0.7.20] — 2026-08-17

### Added

* DSS (Document Security Store) + DPart types; mappings for 3D and
  appearance types.

## [0.7.19] — 2026-08-17

### Added

* `arlington_object` declarations on 41 existing annotation and
  action types (enabled by the 0.7.18 merge fix).

## [0.7.18] — 2026-08-16

### Fixed

* `arlington_object` / `define_field` merge: Arlington metadata now
  merges with hand-coded fields instead of replacing them, and the
  idempotency check compares against the parameter (anonymous
  classes previously skipped loading silently).

## [0.7.17] — 2026-08-16

### Added

* AddActionCatalog, AlternateImage, ActionSound types.

## [0.7.16] — 2026-08-16

### Added

* Thread, Bead, WebCapture family, TrapRegion types.

## [0.7.15] — 2026-08-14

### Added

* `Document#encryption` facade — `encrypt!`/`decrypt!` (40/128/256
  bit) and `.permission_bits`.

## [0.7.14] — 2026-08-14

### Added

* VRI, Thumbnail, Timespan, Viewport, UserProperty types.

### Fixed

* ArgumentError handling in signature verification on tampered DER.

## [0.7.13] — 2026-08-14

### Added

* BoxFitter wired to Frame area tracking; Content::Processor
  inline-image hook.

## [0.7.12] — 2026-08-14

### Fixed

* `Frame#find_available_area` always returned the top-left corner
  regardless of removed areas — rewrote with cursor tracking and
  overlap detection; fixes Composer multi-page flow.

## [0.7.11] — 2026-08-13

### Fixed

* GIF LZW next-code threshold; V5 user-password hash XOR.

## [0.7.10] — 2026-08-11

### Fixed

* Release workflow reverted to metanorma/ci `rubygems-release.yml`
  (the RubyGems trusted publisher is registered for that path).

## [0.7.9] — 2026-08-11

## [0.7.8] — 2026-08-10

### Added

* Parity batch 10 — CMS EnvelopedData public-key decryption,
  inline-image parser (BI/ID/EI with abbreviation expansion),
  forbidden-pattern cleanup.

## [0.7.7] — 2026-08-10

## [0.7.6] — 2026-08-09

### Added

* TIFF uncompressed decode, GIF LZW decode, complete sRGB ICC
  profile with real MD5 ProfileID, polygon inscribed scan.

## [0.7.5] — 2026-08-09

## [0.7.4] — 2026-08-09

### Added

* Batch-7 deepening: V5Writer wired, PKI handler registered, real
  glyph shaping and coverage reporting.

## [0.7.3] — 2026-08-09

## [0.7.2] — 2026-08-09

### Added

* Parity batches 4–6 — hyphenation, thumbnails, table spans and
  multi-page tables, tagged-PDF validation, multi-revision
  traversal, linearization-aware reader, PDF/A deep preflight,
  PDF/X-6 and PDF/VT conformance, 17-module bulk TODO completion
  across conformance/layout/encryption/fonts/images/color.

## [0.7.1] — 2026-08-08

## [0.7.0] — 2026-08-08

### Added — Release infrastructure

* `.github/workflows/rake.yml` — Metanorma CI generic-rake workflow
  for tests on every push, PR, tag, and dispatch.
* `.github/workflows/release.yml` — Metanorma CI rubygems-release
  workflow driven by `workflow_dispatch` with `next_version` input
  or `repository_dispatch` of type `do-release`.
* `RELEASE.md` — documents the publish flow and required secrets.

### Added — Image subsystem

* `Eikogram::Pdf::Image::Audit` — read-only metadata extractor (ImageInfo
  struct per image XObject) with `each_image`, `all`, `oversized`
  helpers.
* `Eikogram::Pdf::Image::Downsampler` — pure-Ruby nearest-neighbour for
  FlateDecode-encoded 8-bpc non-palette images. PNG predictor
  round-trip on both decode and encode. JPEG/JP2K skipped (no
  native deps).
* `Eikogram::Pdf::Task::Optimize#downsample_images!(factor:)` — applies the
  downsampler across every image XObject in the document.

### Added — Layout bidi

* `Eikogram::Pdf::Layout::Bidi` — paragraph-level UAX #9 bidi reordering
  (P2-P3 paragraph level, BD1 type classification, I1/I2 implicit
  levels, L2 reverse by level, L4 paired-bracket mirroring).
* `Eikogram::Pdf::Layout::TextLayouter#layout` calls `Bidi.reorder` before
  line breaking, so Hebrew and Arabic render in visual order.

### Fixed

* Issue #63: `Document::Fonts#add` now extracts the PostScript name
  (name table nameID 6) and uses it in `/BaseFont` (e.g.
  `ABCDEF+MinionPro-Regular` instead of `ABCDEF+EmbeddedFont3132`).
* Issue #64: `Model::Type::Resources#empty?` handles Hash, Array,
  Cos::Dictionary, and PdfArray values via a single
  `empty_collection?` helper.

### Changed

* `Eikogram::Pdf::Task::Optimize.dedup_streams!` now actually rewrites
  references to duplicate streams (was a stub).
* `Eikogram::Pdf::Writer#write_xref_stream` emits a free entry for every
  gap in the oid space, so dedup'd oids don't misalign the reader's
  per-oid index.
* `Eikogram::Pdf::Document::Form#flatten!` stamps each field's `/AP /N`
  appearance stream into the page content via the `/Do` operator
  (was a stubbed no-op).

## [0.3.0] — 2026-08-02

### Added — Semantic PDF diff

* **Eikogram::Pdf::Compare** — semantic PDF comparison engine. Compares two
  PDFs at the structural level: page count, per-page text similarity
  (Levenshtein), font inventory diffs, image count delta, outline
  (bookmark) diffs, metadata (/Info) diffs, and structural (Catalog +
  Trailer key) diffs.
* **Eikogram::Pdf::Compare::Report** — immutable report with `equivalent?`,
  `similarity` (0..1), `summary` string, and `to_h` serialisation.
* **CLI: `eikogram-pdf diff LEFT RIGHT`** — compare two PDFs from the
  command line. Exits 0 if equivalent, 1 if different.
* **Programmatic API**: `Eikogram::Pdf::Compare.compare(left, right)` and
  `Eikogram::Pdf::Compare.equivalent?(left, right)`. Accepts bytes, IO, or
  Document objects.

### Metrics

* 550 specs (was 537), 0 failures, 4 pending.
* 0 rubocop offenses.
* 182 → 185 lib files; 49 → 50 spec files.

## [0.2.1] — 2026-08-02


### Added

* **Form XObjects** (`Document::FormXObject`) — create reusable form
  templates with a Canvas; register on pages and draw via /Do operator.
* **TTF subsetting** (`Font::TrueType::Subsetter`) — real glyph subsetting
  with composite glyph support, loca/glyf/cmap/hmtx rewriting, graceful
  fallback to full embedding.
* **Outline circular-reference fix** — bookmarks now store References
  (not raw Dictionaries), preventing infinite serialization recursion.
* **Document::Outline round-trips** — flat and nested outlines survive
  write + read correctly.

### Metrics

* 537 specs (was 534), 0 failures, 4 pending.
* 0 rubocop offenses.
* 180 → 182 lib files; 47 → 49 spec files.

## [0.2.0] — 2026-08-02


### Added — P0 feature implementations

* **CMap writer** (`Font::CMap::Writer`) — generates valid `/ToUnicode`
  CMap data from glyph-code → Unicode mappings. Supports 1-byte and
  2-byte codespaceranges, supplementary Unicode (UTF-16 surrogate pairs),
  multi-codepoint ligatures, and automatic chunking (≤100 entries per
  `beginbfchar`/`endbfchar` section per PDF spec). Round-trips through
  `Font::CMap::Parser`.

* **Document::Files** (Associated Files / EmbeddedFiles) — embeds files
  as `/Type /EmbeddedFile` streams referenced by `/Type /FileSpec` dicts,
  stored in the Catalog's `/Names /EmbeddedFiles` name tree. Supports
  MIME types, descriptions, and PDF 2.0 `/AF` relationship tagging.
  Round-trips through write + read.

* **XRef stream writer** (PDF 1.5+) — emits binary XRef streams instead
  of classical xref tables. Configurable via
  `config["writer.use_xref_stream"] = true`. `/W [1 3 1]` entry format
  with FlateDecode compression. Round-trips correctly.

* **Object stream packing** (`/Type /ObjStm`) — packs eligible small
  objects (non-stream, non-encrypted, < threshold bytes) into compressed
  object streams. Configurable via `config["writer.pack_object_streams"]
  = true` + `config["writer.object_stream_threshold"]`. Reduces file
  size by 20–50%.

* **Task::Optimize** — real implementation (was a no-op stub). Enables
  FlateDecode compression, XRef stream writing, and ObjStm packing in
  one call: `Eikogram::Pdf::Task::Optimize.call(doc, io: out)`.

* **Document::Outline** (bookmarks/outline write-side) — creates
  `/Outlines` tree on Catalog with flat and nested entries. Each entry
  has `/Title`, `/Parent`, `/First`/`/Last`/`/Next`/`/Prev` links.

* **Fixed CMap Parser** — regex bug: `beginbfchar` line matching didn't
  handle `N beginbfchar` format (with count prefix). Fixed to match
  anywhere in the line. Also added surrogate-pair decoding for
  supplementary Unicode CMaps.

### Configuration additions

```ruby
config["writer.use_xref_stream"]      # bool, default false
config["writer.pack_object_streams"]  # bool, default false
config["writer.object_stream_threshold"]  # int, default 200
```

### Metrics

* 534 specs (was 503), 0 failures, 6 pending.
* 0 rubocop offenses.
* ~85% line coverage.
* 178 → 180 lib files; 44 → 47 spec files.

## [0.1.1] — 2026-08-02

### Housekeeping

* **Layout/Composer extracted to sibling `arroolio` gem.** Eikogram::Pdf is now
  pure PDF: bytes ↔ model. No page templates, no flows, no Knuth-Plass,
  no tables, no SVG. Removed `lib/eikogram/pdf/layout/`, `lib/eikogram/pdf/composer.rb`,
  `lib/eikogram/pdf/layout.rb`, `spec/eikogram/pdf/layout/`, `TODO.layout/`.
* **Removed `rexml` runtime dependency** (was only needed for the FO
  parser, which moved to Arroolio).
* **Fixed all 12 rubocop offenses.** 0 offenses remaining. Disabled
  `RSpec/DescribeClass` (legitimate string describes in integration tests).
* **Added SimpleCov** (opt-in via `COVERAGE=1` env var). Current line
  coverage: **84.5%**. Grouped by Source / Model / Filters / Content /
  Font / Encryption / Tasks / CLI / Document.
* **Replaced 3 `pending` specs with `skip`** — clearer exit semantics
  for strict CI runs.
* **Fixed `Model::Cos::Stream#as_parms_list`** — Hash parms now
  correctly wraps to `[parms]` instead of `Array(parms)` which
  produced `[[:k, :v], ...]`. Bug was hidden by tests that didn't
  exercise DecodeParms as a Hash through the Stream facade.
* **Renamed CMap format dispatchers** — `parse_format_4` →
  `parse_format_four`, etc. (rubocop `Naming/VariableNumber`).
* **README/CLAUDE.md** updated to reflect pure-PDF scope; layout
  concerns documented as living in `arroolio`.

### Verified

* 503 examples, 0 failures, 3 pending (conformance specs awaiting
  fixture corpus).
* 0 rubocop offenses.
* `gem build eikogram-pdf.gemspec` produces `eikogram-pdf-0.1.1.gem`.
* End-to-end round-trip: build PDF → write → read → extract text →
  matches.

## [0.1.0] — 2026-08-02

### Initial release

Pure-Ruby PDF library: byte-level reader, Arlington-model-driven typed
domain model, and serializer.

* Source: bytes → tokens → COS graph.
* Model: typed COS values + Type::* semantics, sourced from vendored
  Arlington PDF Model TSVs (ISO 32000-2:2020).
* Filter pipeline: FlateDecode, ASCII-Hex, ASCII-85, LZW, RunLength,
  CCITTFax, DCT, JPX, JBIG2, Crypt.
* Content: 52 content-stream operators + Canvas drawing API.
* Encryption: RC4 (pure Ruby), AES (OpenSSL), StandardSecurityHandler
  (V1-V6 / R2-R6).
* Font machinery: AFM parser, 5 encoding tables, CMap parser, TrueType
  file parser (head/hhea/hmtx/cmap/OS-2), Type1 metrics.
* Image loaders: JPEG, PNG, PDF page import.
* Tasks: ExtractText (with /ToUnicode CMap), ExtractImages, Merge,
  Optimize.
* CLI: version, info, tree, merge, extract-text/images, encrypt,
  decrypt, optimize, form.
* Conformance: PDF/A + PDF/UA rule subsets.
* Round-trip property tested against ISO 32000-2 Annex H examples
  (12 PDFs).

## [Unreleased]

### Added — 2026-08-01 (layout engine session)

**Full layout engine + XSL-FO pipeline (TODO.layout 01–17).**

* `Eikogram::Pdf::Layout::FontMetrics` (AfmMetrics + TrueTypeMetrics) +
  `GlyphMeasurer` — real glyph widths for the 14 standard Type1 fonts
  (via Adobe AFM, now vendored) and any TTF/OTF (via head/hhea/hmtx/
  cmap/OS-2 table parsers). Replaces the 0.5×font_size estimate; matches
  Adobe metrics to 0.01pt.
* `Eikogram::Pdf::Layout::TextLayout` — Greedy and Knuth-Plass line breaking
  with real glyph metrics, alignment (left/right/center/justify),
  hyphenation hooks, and break-opportunity finder that handles
  multi-run paragraphs (bold spans, hyperlinks).
* `Eikogram::Pdf::Layout::PageFlow` + `Flowable` + `Frame` — flowing-text
  engine with split-on-page-break for paragraphs/tables, keep-together,
  page-break-before/after, and a two-pass static-content render for
  `fo:page-number` and `fo:page-number-citation`.
* `Eikogram::Pdf::Layout::Table` + `TableLayout::Fixed` + `TableLayout::Auto`
  + `TableFlowable` + `TableRenderer` — fixed-width and CSS 2.1
  auto-width column layout, row/col spans, header row repeat across
  page breaks.
* `Eikogram::Pdf::Layout::PageTemplate` + `Region` + `PageSequenceMaster` +
  `StaticContent` — page geometry with 5 regions (body/before/after/
  start/end) and odd/even/first/last/blank page-template selection.
* `Eikogram::Pdf::Layout::Leader` + `FieldRun`s (PageNumberField,
  PageNumberCitationField, PageCountField) — TOC leaders and
  page-number fields, resolved via the two-pass layout.
* `Eikogram::Pdf::Layout::SVG::*` — SVG → PDF renderer supporting path data,
  rect/circle/ellipse/line/polyline/polygon, text, image (with
  data: URI), nested groups with transforms, and presentational
  styling. New SVG element = one Element subclass.
* `Eikogram::Pdf::Layout::FO::*` — XSL-FO parser (REXML-based) + PropertyResolver
  (inheritance + shorthand expansion) + MasterBuilder + FlowBuilder +
  Compiler. End-to-end: `Eikogram::Pdf.render_fo(xml, io:)` produces a PDF.
* `Eikogram::Pdf.parse_fo(xml)` and `Eikogram::Pdf.render_fo(xml, path_or_io:)` top-level
  entry points.

### Fixed — 2026-08-01 (layout engine session)

* `Eikogram::Pdf::Font::AFMParser` — handle `StartCharMetrics 315` (with count),
  not just bare `StartCharMetrics`.
* `Eikogram::Pdf::Font::GlyphList` — accept both canonical hex format and
  literal-Unicode repackagings of glyphlist.txt.
* `Eikogram::Pdf::Filter::FlateDecode` — `out << unfiltered.pack("C*")` so PNG
  predictor output is concatenated correctly (was appending Array to
  String).
* `Eikogram::Pdf::Model::Cos::Stream#decoded_stream` — use type-checked
  `as_filter_list` / `as_parms_list` helpers instead of `Array(...)`,
  which silently converts a Hash `DecodeParms` to `[[:k, :v], ...]`
  and bypasses the predictor.
* `Eikogram::Pdf::Source::ObjectReader#load_from_objstm` — unpack the
  `[oid, value]` pair from ObjectStreamReader and re-wrap via
  `document.wrap` so type-dispatch (Catalog, Pages, etc.) works for
  compressed objects.
* `Eikogram::Pdf::Document::Pages#count` — dereference Reference-typed `/Count`
  before treating as Integer; fall back to walking the Kids tree.
* `Eikogram::Pdf::Document::Pages#walk` — robust against Reference-typed
  `/Kids` arrays (common in FOP output).

### Added — 2026-07-30 (session 2)

**Phase 2 — COS layer (TODOs 08–14).**

* `Eikogram::Pdf::Model::Object` — base wrapper with `value`, `oid`, `gen`,
  `document`; `indirect?`, `must_be_indirect?`, `deref`, `pdf_type`.
* `Eikogram::Pdf::Model::Reference` — frozen value object by `(oid, gen)`,
  hashable, comparable, serialises as `"5 0 R"`.
* `Eikogram::Pdf::Model::PdfArray < Object` — Enumerable wrapper around an
  Array of PDF values, with full mutation API and oid/gen/document
  support for indirect arrays.
* `Eikogram::Pdf::Model::Rectangle` — immutable `[llx lly urx ury]` value
  with `width`, `height`, `left`/`right`/`top`/`bottom`.
* `Eikogram::Pdf::Model::Matrix` — immutable `[a b c d e f]` affine with the
  PDF-correct column-vector composition (`M1 * M2` applies M2 then
  M1) and translate/scale/rotate/skew factories.
* `Eikogram::Pdf::Model::Date` — PDF date `D:YYYYMMDDHHmmSSOHH'mm'` <-> `Time`.
* `Eikogram::Pdf::Model::Cos::NameEncoding` — Symbol <-> `/...` wire format
  with `#xx` escape encode/decode.
* `Eikogram::Pdf::Model::Cos::StringEncoding` — text/binary string helpers:
  UTF-16BE BOM detection, full PDFDocEncoding table (Appendix D.2),
  PDFDocEncoding <-> UTF-8 conversion.
* `Eikogram::Pdf::Model::Cos::Fields::Field` — typed field metadata with
  `resolved_types`, `valid_value?`, Arlington slot.
* `Eikogram::Pdf::Model::Cos::Fields` converters: Dictionary, Array, String,
  PDFByteString, Date, Rectangle, Integer — selected by `usable_for?`
  and applied in order via `Fields.apply`.
* `Eikogram::Pdf::Model::Cos::Dictionary` — base class with `define_field`,
  `field`, `each_field`, type registry (`register_type`/`lookup_type`),
  `[]`/`[]=` with full pipeline (default -> dereference -> unbox ->
  convert), `each`/`each_raw`, `validate`.
* `Eikogram::Pdf::Model::Cos::Stream < Dictionary` — raw-bytes holder with
  `decoded_stream` / `encoded_stream=` that drives `Eikogram::Pdf::Filter`.
* `Eikogram::Pdf::Document` — top-level facade with `wrap`, `add`,
  `object`/`dereference`, `register_listener`/`dispatch_message`.

**Phase 5 partial — Filters (TODOs 34–36).**

* `Eikogram::Pdf::Filter` module + registry; `Filter.apply(bytes, filters:,
  parms:, direction:, document:)` chains decoders/encoders.
* `Eikogram::Pdf::Filter::Base` — included interface; subclasses call
  `register_as "Name"`.
* `Eikogram::Pdf::Filter::FlateDecode` — zlib + PNG predictor unfiltering
  (None/Sub/Up/Average/Paeth).
* `Eikogram::Pdf::Filter::ASCIIHexDecode` — hex <-> bytes with EOD marker `>`.

**Phase 6 — Arlington layer (TODOs 45–53).**

* Vendored `data/eikogram/pdf/arlington/latest/*.tsv` — 613 TSV files from
  `~/src/pdfa/arlington-pdf-model/tsv/latest/`. Single source of
  truth for PDF object model.
* `Eikogram::Pdf::Arlington::Loader` — lazy TSV reader with `(name, version)`
  memoisation. `object_definition("Catalog")` returns a parsed
  `ObjectDefinition`.
* `Eikogram::Pdf::Arlington::ObjectDefinition` / `FieldDefinition` — typed
  records for one TSV / one row. FieldDefinition exposes bare types,
  required/predicate-split required, links, possible-value lists.
* `Eikogram::Pdf::Arlington::Type` — the 17 type symbols + validity check.
* `Eikogram::Pdf::Arlington::PdfVersion` — Comparable value object with full
  `.from_tsv_cell` parsing (plain, `fn:Extension(name, ver)`, `fn:Eval`).
* `Eikogram::Pdf::Arlington::Predicate::Lexer/Parser/AST/Evaluator/Context`
  — full `fn:` mini-DSL: tokeniser, recursive-descent parser
  (logical ops require parens per spec), evaluator with `@key`,
  `parent::`, `trailer::` path resolution, and BinOp/UnaryOp/LogicalOp
  evaluation.
* `Eikogram::Pdf::Arlington::Predicate::Functions` registry + 6 built-in
  groups (OCP: one file per category):
  - `version.rb` — SinceVersion, BeforeVersion, Deprecated,
    IsPDFVersion, Extension.
  - `presence.rb` — IsRequired, IsPresent, NotPresent.
  - `logical.rb` — Eval, Not, And, Or.
  - `arithmetic.rb` — ArrayLength, StringLength, RequiredValue,
    BitSet, BitsClear, BitsSet, KeyNameIsColorant, NoCycle.
  - `reference.rb` — MustBeDirect, MustBeIndirect.
  - `file.rb` — FileSize.
* `Dictionary.arlington_object "Name"` — pulls field metadata from
  the matching TSV at class-load time and feeds it through
  `define_field`. Type mapping from the 17 Arlington symbols to Ruby
  classes (booleans -> [TrueClass, FalseClass], name -> Symbol,
  rectangle -> Rectangle, etc.).

**Phase 15 partial — fixture corpus sourcing (TODOs 148, 158).**

* `claricle/pdf-core-examples` forked from
  `pdf-association/pdf-core-examples` (private). The `ci` team is on
  both `eikogram/eikogram-pdf-ruby` and `claricle/pdf-core-examples`, so
  `claricle-ci` (already on `ci`) can pull examples in CI using
  `CLARICLE_CI_PAT_TOKEN`.
* TODO 148 updated: corpus is fetched (not committed) via
  `rake fixtures:pull`; `spec/fixtures/pdf-core-examples/` is
  gitignored.
* TODO 158 added: GitHub Actions workflow that pulls the corpus
  before rspec.

### Stats

* 163 specs, 0 failures, 0 rubocop offenses.
* 39 source files under `lib/`, 12 spec files under `spec/`.
* 613 vendored TSVs under `data/eikogram/pdf/arlington/latest/`.
* 158 TODO files in `TODO.general-rels/` (added 158 for CI).

### Code quality

* Pure Ruby `autoload` everywhere; no `require_relative` in lib/.
* No `respond_to?` for type checks, no `instance_variable_set/get`,
  no `send` to private methods.
* `# frozen_string_literal: true` on every `.rb`.
* Real instances in specs, never `double()`.

---

### Added — 2026-07-30

**0.1.0 — initial scaffold.**

The eikogram-pdf gem is created as a pure-Ruby PDF library modelled on the
sibling `postscript` gem and HexaPDF, with the PDF object model driven
directly by the vendored Arlington PDF Model TSVs.

* Project skeleton: gemspec, Gemfile, Rakefile (default = spec +
  rubocop), `.rspec`, `.rubocop.yml` (Cimas base + rspec/performance/
  rake plugins), `.gitignore`, `.gitattributes` (TSV EOL=LF).
* `Eikogram::Pdf::PdfConstants` — PDF lexical constants (header magic, EOL,
  whitespace, delimiters, version enumeration, keywords) per
  ISO 32000-2:2020 s7.2.
* `Eikogram::Pdf::Error` hierarchy — typed errors for every failure mode:
  `ParseError` (with `source_position`), `LexError`, `SyntaxError`,
  `MalformedPdfError` (with `recovered?`), `SerializeError`,
  `FilterError` (with `filter_name`), `EncryptionError`,
  `UnsupportedVersionError`, `ObjectReferenceError` (with oid/gen),
  `ValidationError` (with field/predicate names).
* `Eikogram::Pdf::Configuration` — per-Document frozen settings hash with
  deep-merge. Defaults for malformed-PDF recovery, auto-decrypt,
  invalid-string handling.
* `Eikogram::Pdf::DataDir` — resolves paths under the gem's bundled
  `data/eikogram/pdf/` (Arlington TSVs, AFM, ICC, etc.).
* Top-level `lib/eikogram/pdf.rb` autoload tree for all planned namespaces
  (Source, Model, Arlington, Filter, Content, Encryption,
  DigitalSignature, Font, FontLoader, ImageLoader, Layout, Task,
  Serializer, Writer, Importer, Revision(s), XrefSection, Document,
  Composer, CLI). Lazy: file not loaded until constant accessed.
* `Rakefile` `arlington:refresh` task to re-vendor TSVs from
  `~/src/pdfa/arlington-pdf-model/tsv/latest/`.
* `CLAUDE.md` onboarding doc.
* `TODO.general-rels/` work-breakdown structure (157 entries across
  16 phases).

### Architecture

Mirrors `postscript`'s layered split (Source / Model / Serializer)
extended for PDF's needs. The differentiator vs HexaPDF is that
field metadata is loaded at runtime from the vendored Arlington TSVs
(single source of truth) rather than hand-coded via `define_field`.

### Code quality

* Pure Ruby `autoload` everywhere; no `require_relative` in lib/.
* No `respond_to?` for type checks, no `instance_variable_set/get`,
  no `send` to private methods.
* `# frozen_string_literal: true` on every `.rb`.
* Real instances in specs, never `double()`.
