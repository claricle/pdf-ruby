# frozen_string_literal: true

require "spec_helper"
require_relative "../../support/fuzz_helpers"

# The Context architecture (CONTEXT-ARCHITECTURE.md): every piece of
# class-level state is either GLOBAL READ-ONLY (built once, deep-frozen,
# shareable with every Ractor) or CONTEXT (per Ractor, in
# Eikogram::Pdf::Context). These specs prove both halves from inside a
# worker Ractor. A Ractor.new block cannot capture the enclosing example, so
# every class inside it is fully qualified.
RSpec.describe "Eikogram::Pdf context architecture" do
  let(:fixture) { FuzzHelpers.pdf_bytes(1) }
  let(:document) { Eikogram::Pdf.parse(fixture) }

  # Every built-in conformance profile (GLOBAL READ-ONLY rule sets). A
  # method, not a constant: the warm-up below runs before any example, and a
  # worker-Ractor example must not capture it.
  def built_in_rulesets
    [
      Eikogram::Pdf::Conformance::PdfA::SHARED,
      Eikogram::Pdf::Conformance::PdfA::PREFLIGHT_DEEP,
      Eikogram::Pdf::Conformance::PdfA::PREFLIGHT_NO_EMBED,
      Eikogram::Pdf::Conformance::PdfA::A1_SPECIFIC,
      Eikogram::Pdf::Conformance::PdfA::A2_SPECIFIC,
      Eikogram::Pdf::Conformance::PdfA::A3_SPECIFIC,
      Eikogram::Pdf::Conformance::PdfA::A4_SPECIFIC,
      Eikogram::Pdf::Conformance::PdfA::A1,
      Eikogram::Pdf::Conformance::PdfA::A2,
      Eikogram::Pdf::Conformance::PdfA::A3,
      Eikogram::Pdf::Conformance::PdfA::A4,
      Eikogram::Pdf::Conformance::PdfA4Deep::RULESET,
      Eikogram::Pdf::Conformance::PdfUA::RULESET,
      Eikogram::Pdf::Conformance::PdfUA2Deep::RULESET,
      Eikogram::Pdf::Conformance::PdfUATaggingDeep::RULESET,
      Eikogram::Pdf::Conformance::PdfX::SHARED,
      Eikogram::Pdf::Conformance::PdfX::X1A,
      Eikogram::Pdf::Conformance::PdfX::X3,
      Eikogram::Pdf::Conformance::PdfX::X4,
      Eikogram::Pdf::Conformance::PdfX::X6,
      Eikogram::Pdf::Conformance::PdfVT::SHARED,
      Eikogram::Pdf::Conformance::PdfVT::VT1,
      Eikogram::Pdf::Conformance::PdfVT::VT2,
      Eikogram::Pdf::Conformance::Pades::SHARED,
      Eikogram::Pdf::Conformance::Pades::BB,
      Eikogram::Pdf::Conformance::Pades::BT,
      Eikogram::Pdf::Conformance::Pades::BLT,
      Eikogram::Pdf::Conformance::Pades::BLTA,
      Eikogram::Pdf::Conformance::Pdf2AF::RULESET,
      Eikogram::Pdf::Conformance::TaggedPdf::RULESET,
      Eikogram::Pdf::Conformance::Ltv::RULESET,
    ]
  end

  # Other GLOBAL READ-ONLY tables reached by the public API (layout, fonts,
  # content processing, encryption, comparison, colour).
  def read_only_tables
    [
      Eikogram::Pdf::Configuration::DEFAULTS,
      Eikogram::Pdf::Font::GlyphList::TABLE,
      Eikogram::Pdf::Font::Encoding::StandardEncoding::GLYPH_NAMES,
      Eikogram::Pdf::Font::Encoding::StandardEncoding::TABLE,
      Eikogram::Pdf::Font::TrueType::Cmap.const_get(:PREFERRED_SUBTABLES, false),
      Eikogram::Pdf::FontLoader::VariantFromName::BASE_MAP,
      Eikogram::Pdf::FontResolver::DEFAULT_SEARCH_PATHS,
      Eikogram::Pdf::Layout::Style::PRESETS,
      Eikogram::Pdf::Layout::PageStyle::PAGE_SIZES,
      Eikogram::Pdf::Layout::ListBox::MARKERS,
      Eikogram::Pdf::Layout::RomanNumeral::MAPPINGS,
      Eikogram::Pdf::Layout::Hyphenation::PATTERNS_EN,
      Eikogram::Pdf::Content::Processor::EXTGSTATE_SCALARS,
      Eikogram::Pdf::Encryption::V4_AESV2_FILTERS,
      Eikogram::Pdf::Compare::Report::EMPTY_DIFF,
      Eikogram::Pdf::Color::DefaultProfile::SRGB_SIGNATURE,
      Eikogram::Pdf::Conformance::StructureElements::EXPECTED_CHILDREN,
      Eikogram::Pdf::Conformance::StructureElements::REQUIRED_ATTRIBUTES,
    ]
  end

  # Load the gem in the main Ractor first, exactly as an application does
  # before spawning workers: Ruby 3.4+ can autoload inside a worker Ractor,
  # earlier rubies raise Ractor::UnsafeError ("require by autoload on
  # non-main Ractor is not supported").
  # rubocop:disable-next RSpec/BeforeAfterAll -- the warm-up must run once, in the main Ractor, before any example spawns workers
  before(:all) do
    Eikogram::Pdf::Font::GlyphList.table
    Eikogram::Pdf::Configuration::DEFAULTS
    Eikogram::Pdf::Content::Operator.eager_load!
    Eikogram::Pdf::Filter.eager_load!
    Eikogram::Pdf::Arlington::Predicate::Functions.registry
    Eikogram::Pdf::Arlington::Loader.object_definition("Catalog")
    Eikogram::Pdf::Model::Type::Catalog.field(:Pages)
    Eikogram::Pdf::Destination::Fit.types
    Eikogram::Pdf::Layout::TextShaper.implementation
    Eikogram::Pdf::Document::Fonts.loaders
    # The conformance profiles, the validator, the layout presets and the
    # metadata/XMP path (lutaml is loaded here, in the main Ractor).
    built_in_rulesets.each(&:name)
    Eikogram::Pdf::Conformance::PdfA.profiles
    Eikogram::Pdf::Conformance::PdfX.profiles
    Eikogram::Pdf::Conformance::PdfVT.profiles
    Eikogram::Pdf::Conformance::Pades.profiles
    read_only_tables.each { |table| Ractor.shareable?(table) }
    fixture = FuzzHelpers.pdf_bytes(1)
    document = Eikogram::Pdf.parse(fixture)
    Eikogram::Pdf::Validator.validate(document)
    Eikogram::Pdf::Layout::Style.new(:title)
    Eikogram::Pdf::Writer.write(document, StringIO.new)
    document.info.title = "Warm"
    document.metadata.title
    document.info.producer
    document.metadata.to_xmp
    Eikogram::Pdf::Lens.validate(fixture)
  end

  describe "GLOBAL READ-ONLY state" do
    it "shares one frozen, shareable Adobe Glyph List" do
      table = Eikogram::Pdf::Font::GlyphList::TABLE

      expect(table).to be_frozen
      expect(Ractor.shareable?(table)).to be(true)
      expect(Eikogram::Pdf::Font::GlyphList.table).to be(table)
    end

    it "reads the glyph list from a worker Ractor" do
      glyph = ractor_result(worker_ractor do
        Eikogram::Pdf::Font::GlyphList.unicode_for("eacute")
      end)

      expect(glyph).to eq(Eikogram::Pdf::Font::GlyphList.unicode_for("eacute"))
    end

    it "shares one frozen, shareable configuration defaults table" do
      defaults = Eikogram::Pdf::Configuration::DEFAULTS

      expect(defaults).to be_frozen
      expect(Ractor.shareable?(defaults)).to be(true)
    end

    it "reads the configuration defaults from a worker Ractor" do
      depth = ractor_result(worker_ractor do
        Eikogram::Pdf::Configuration.new["parser.max_nesting_depth"]
      end)

      expect(depth).to eq(100)
    end

    it "publishes every built-in registry as shareable content" do
      Eikogram::Pdf::Annotation.subtypes
      Eikogram::Pdf::Action.types
      Eikogram::Pdf::Color::ColorSpace.names
      Eikogram::Pdf::Content::ColorSpace.families
      Eikogram::Pdf::Encryption::SecurityHandler.lookup("Standard")
      Eikogram::Pdf::ImageLoader.loaders
      Eikogram::Pdf::Document::Fonts.loaders
      published = Eikogram::Pdf::Context.send(:published_registries)

      expect(published).not_to be_nil
      expect(Ractor.shareable?(published)).to be(true)
      %i[content_operators filters arlington_predicates annotations actions
         color_spaces destination_fits content_color_spaces security_handlers
         image_loaders font_loaders].each do |name|
        expect(published).to have_key(name), "registry #{name} was not published"
        expect(Ractor.shareable?(published[name])).to be(true)
      end
    end

    it "gives a worker Ractor the published operator catalogue" do
      names = ractor_result(worker_ractor do
        Eikogram::Pdf::Content::Operator.names.size
      end)

      expect(names).to eq(Eikogram::Pdf::Content::Operator.names.size)
      expect(names).to be_positive
    end

    it "gives a worker Ractor the published field sets" do
      field = ractor_result(worker_ractor do
        Eikogram::Pdf::Model::Type::Catalog.field(:Pages).pdf_name
      end)

      expect(field).to eq(:Pages)
    end

    it "gives a worker Ractor the published /Type map" do
      klass = ractor_result(worker_ractor do
        Eikogram::Pdf::Model::Cos::Dictionary.lookup_type(:Catalog)
      end)

      expect(klass).to eq(Eikogram::Pdf::Model::Type::Catalog)
    end

    it "keeps every built-in conformance profile frozen and shareable" do
      built_in_rulesets.each do |ruleset|
        expect(ruleset).to be_frozen, "#{ruleset.name} is not frozen"
        expect(Ractor.shareable?(ruleset)).to be(true), "#{ruleset.name} is not shareable"
        expect(ruleset.rules).not_to be_empty
      end
    end

    it "keeps the profile catalogues shareable" do
      [Eikogram::Pdf::Conformance::PdfA::LEVEL_RULESETS,
       Eikogram::Pdf::Conformance::PdfVT::LEVEL_RULESETS,
       Eikogram::Pdf::Conformance::Pades::LEVEL_RULESETS].each do |levels|
        expect(Ractor.shareable?(levels)).to be(true)
      end
    end

    it "keeps the tables the public API reads frozen and shareable" do
      read_only_tables.each do |table|
        expect(table).to be_frozen, "#{table.inspect[0, 40]} is not frozen"
        expect(Ractor.shareable?(table)).to be(true), "#{table.inspect[0, 40]} is not shareable"
      end
    end

    it "closes a built-in profile for registration" do
      rule = Eikogram::Pdf::Conformance::Rule.new(
        id: "spec", description: "spec", severity: :error, spec_clause: "spec",
        check: ->(_doc) {}
      )

      expect { Eikogram::Pdf::Conformance::PdfA::A2.register(rule) }.to raise_error(FrozenError)
    end
  end

  describe "CONTEXT state" do
    it "gives each Ractor its own context" do
      main_id = Eikogram::Pdf.context.object_id
      worker_id = ractor_result(worker_ractor { Eikogram::Pdf.context.object_id })

      expect(worker_id).not_to eq(main_id)
    end

    it "gives each Ractor its own logger" do
      Eikogram::Pdf.logger = Logger.new($stdout)

      worker_logger = ractor_result(worker_ractor do
        Eikogram::Pdf.logger.class.name
      end)

      expect(worker_logger).to eq("Logger")
      expect(Eikogram::Pdf.logger).to be_a(Logger)
    end

    it "keeps a registered text shaper out of the other Ractors" do
      shaper = Struct.new(:shape) do
        def shape(*); end
      end.new

      previous = Eikogram::Pdf::Layout::TextShaper.implementation
      Eikogram::Pdf::Layout::TextShaper.implementation = shaper
      worker_shaper = ractor_result(worker_ractor do
        Eikogram::Pdf::Layout::TextShaper.implementation.nil?
      end)

      expect(Eikogram::Pdf::Layout::TextShaper.implementation).to be(shaper)
      expect(worker_shaper).to be(true)
    ensure
      # Later specs in this Ractor rely on the default shaper.
      Eikogram::Pdf::Layout::TextShaper.implementation = previous
    end

    it "keeps a registry entry registered inside a worker out of the main Ractor" do
      registered = ractor_result(worker_ractor do
        Eikogram::Pdf::Destination::Fit.register(:WorkerOnly, Class.new)
        Eikogram::Pdf::Destination::Fit.registry.key?(:WorkerOnly)
      end)

      expect(registered).to be(true)
      expect(Eikogram::Pdf::Destination::Fit.registry).not_to have_key(:WorkerOnly)
    end

    it "gives each Ractor its own registry table, seeded from the published one" do
      main_registry = Eikogram::Pdf::Destination::Fit.registry
      worker_id, worker_keys = ractor_result(worker_ractor do
        registry = Eikogram::Pdf::Destination::Fit.registry
        [registry.object_id, registry.keys]
      end)

      expect(worker_id).not_to eq(main_registry.object_id)
      expect(worker_keys).to eq(main_registry.keys)
    end

    it "memoizes the Arlington definitions per Ractor" do
      main_definition = Eikogram::Pdf::Arlington::Loader.object_definition("Catalog")
      worker_definition = ractor_result(worker_ractor do
        Eikogram::Pdf::Arlington::Loader.object_definition("Catalog").object_id
      end)

      expect(worker_definition).not_to eq(main_definition.object_id)
    end

    it "builds an explicit context with defaults" do
      context = Eikogram::Pdf::Context.new

      expect(context.logger).to be_a(Logger)
      expect(context.text_shaper).to be_nil
      expect(context.registry(:content_operators)).to be_a(Hash)
      expect(context.loaded?(:content_operators)).to be(false)
    end
  end

  describe "a whole operation inside a worker Ractor" do
    it "parses a document and reads its model" do
      pages, catalog_type, mediabox = ractor_result(worker_ractor(fixture) do |bytes|
        document = Eikogram::Pdf.parse(bytes)
        rect = document.pages.first[:MediaBox]
        [document.pages.size, document.catalog[:Type], [rect.llx, rect.lly, rect.urx, rect.ury]]
      end)
      rect = Eikogram::Pdf.parse(fixture).pages.first[:MediaBox]

      expect(pages).to eq(1)
      expect(catalog_type).to eq(:Catalog)
      expect(mediabox).to eq([rect.llx, rect.lly, rect.urx, rect.ury])
    end

    it "round-trips a stream through a filter" do
      round_tripped = ractor_result(worker_ractor do
        bytes = Eikogram::Pdf::Filter.apply(
          "stream bytes", filters: [:FlateDecode], parms: [nil],
                          direction: :encode, document: nil
        )
        Eikogram::Pdf::Filter.apply(
          bytes, filters: [:FlateDecode], parms: [nil],
                 direction: :decode, document: nil
        )
      end)

      expect(round_tripped).to eq("stream bytes")
    end

    it "reads a content stream operator" do
      operator = ractor_result(worker_ractor do
        Eikogram::Pdf::Content::Operator["re"].name
      end)

      expect(operator).to eq("re")
    end

    it "serializes a document" do
      bytes = ractor_result(worker_ractor(fixture) do |source|
        io = StringIO.new
        Eikogram::Pdf::Writer.write(Eikogram::Pdf.parse(source), io)
        io.string
      end)

      expect(bytes).to start_with("%PDF-")
      expect(bytes).to end_with("%%EOF\n")
    end

    it "inspects a document: catalog, pages, /Info and metadata" do
      inspected = ractor_result(worker_ractor(fixture) do |source|
        doc = Eikogram::Pdf.parse(source)
        doc.info.title = "Worker title"
        doc.metadata.author = "Worker author"
        [doc.catalog[:Type], doc.pages.count, doc.metadata.title, doc.info.title, doc.metadata.author]
      end)

      expect(inspected).to eq([:Catalog, 1, "Worker title", "Worker title", "Worker author"])
    end

    it "writes a document carrying /Info and XMP metadata" do
      bytes = ractor_result(worker_ractor(fixture) do |source|
        doc = Eikogram::Pdf.parse(source)
        doc.metadata.title = "Worker title"
        io = StringIO.new
        Eikogram::Pdf::Writer.write(doc, io)
        io.string
      end)

      expect(bytes).to start_with("%PDF-")
      expect(Eikogram::Pdf.parse(bytes).metadata.title).to eq("Worker title")
    end

    it "runs the structural validator" do
      messages = ractor_result(worker_ractor(fixture) do |source|
        Eikogram::Pdf::Validator.validate(Eikogram::Pdf.parse(source))
      end)

      expect(messages).to eq(Eikogram::Pdf::Validator.validate(document))
    end

    it "validates against a built-in conformance profile" do
      profile, count = ractor_result(worker_ractor(fixture) do |source|
        result = Eikogram::Pdf::Conformance::PdfA.validate(Eikogram::Pdf.parse(source), level: :a2b)
        [result.profile, result.violations.count]
      end)

      expect(profile).to eq("PDF/A-2")
      expect(count).to be_positive
    end

    it "lists and runs every conformance profile family" do
      names = ractor_result(worker_ractor(fixture) do |source|
        doc = Eikogram::Pdf.parse(source)
        [
          Eikogram::Pdf::Conformance::PdfA.profiles.keys,
          Eikogram::Pdf::Conformance::PdfX.profiles.keys,
          Eikogram::Pdf::Conformance::PdfVT.profiles.keys,
          Eikogram::Pdf::Conformance::Pades.profiles.keys,
          Eikogram::Pdf::Conformance::PdfUA::RULESET.validate(doc).profile,
          Eikogram::Pdf::Conformance::PdfUA2Deep::RULESET.validate(doc).profile,
          Eikogram::Pdf::Conformance::PdfUATaggingDeep::RULESET.validate(doc).profile,
          Eikogram::Pdf::Conformance::PdfA4Deep::RULESET.validate(doc).profile,
          Eikogram::Pdf::Conformance::PdfX::X4.validate(doc).profile,
          Eikogram::Pdf::Conformance::PdfVT::VT2.validate(doc).profile,
          Eikogram::Pdf::Conformance::Pades::BLTA.validate(doc).profile,
          Eikogram::Pdf::Conformance::Pdf2AF::RULESET.validate(doc).profile,
          Eikogram::Pdf::Conformance::TaggedPdf::RULESET.validate(doc).profile,
          Eikogram::Pdf::Conformance::Ltv::RULESET.validate(doc).profile,
          Eikogram::Pdf::Conformance::StructureElements.validate(doc).profile,
        ]
      end)

      expect(names.first(4)).to eq([%i[a1b a1a a2b a2a a3b a3a a4], %i[x1a x3 x4 x6], %i[vt1 vt2],
                                    %i[B-B B-T B-LT B-LTA]])
      expect(names.drop(4)).to eq(["PDF/UA-1", "PDF/UA-2-deep", "PDF/UA-tagging-deep", "PDF/A-4-deep",
                                   "PDF/X-4", "PDF/VT-2", "PAdES-B-LTA", "PDF 2.0 AF", "TaggedPDF",
                                   "LTV", "structure-elements"])
    end

    it "validates through the lens without a profile" do
      report = ractor_result(worker_ractor(fixture) do |source|
        Eikogram::Pdf::Lens.validate(source).class.name
      end)

      expect(report).to eq("LensCore::Report")
    end

    it "reads the layout presets and the Roman numeral table" do
      values = ractor_result(worker_ractor do
        [Eikogram::Pdf::Layout::Style.new(:title).font_size,
         Eikogram::Pdf::Layout::Style.new(:base).fill_color,
         Eikogram::Pdf::Layout::PageStyle::PAGE_SIZES[:A4],
         Eikogram::Pdf::Layout::RomanNumeral.convert(2024)]
      end)

      expect(values).to eq([24, [0, 0, 0], [595.28, 841.89], "MMXXIV"])
    end

    it "reads the font, encryption and content-processing tables" do
      values = ractor_result(worker_ractor do
        [
          Eikogram::Pdf::Font::Encoding::StandardEncoding::GLYPH_NAMES[0x20],
          Eikogram::Pdf::FontLoader::VariantFromName::BASE_MAP.keys,
          Eikogram::Pdf::FontResolver::DEFAULT_SEARCH_PATHS.first,
          Eikogram::Pdf::Encryption::V4_AESV2_FILTERS[:StrF],
          Eikogram::Pdf::Content::Processor::EXTGSTATE_SCALARS[:LW].first,
          Eikogram::Pdf::Compare::Report::EMPTY_DIFF.keys,
          Eikogram::Pdf::Color::DefaultProfile::SRGB_SIGNATURE,
          Eikogram::Pdf::Layout::Hyphenation.split("example").class.name,
        ]
      end)

      expect(values[0]).to eq("space")
      expect(values[1..6]).to eq([%w[Helvetica Times Courier], "/System/Library/Fonts", :StdCF,
                                  :line_width, %i[added removed common changed], "acsp"])
      expect(values[7]).to eq("Array")
    end
  end
end
