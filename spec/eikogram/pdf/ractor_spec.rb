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
    fixture = FuzzHelpers.pdf_bytes(1)
    Eikogram::Pdf::Writer.write(Eikogram::Pdf.parse(fixture), StringIO.new)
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
  end
end
