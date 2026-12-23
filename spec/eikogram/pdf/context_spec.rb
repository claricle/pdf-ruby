# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Pdf::Context do
  # A stand-in class for the per-class metadata slots.
  let(:owner) { Class.new }

  describe ".store" do
    it "is the Ractor-local storage of the current Ractor" do
      expect(described_class.store).to be(Ractor.current)
    end

    it "differs between Ractors" do
      # rubocop:disable-next RSpec/DescribedClass
      worker_store = ractor_result(worker_ractor { Eikogram::Pdf::Context.store.object_id })

      expect(worker_store).not_to eq(described_class.store.object_id)
    end
  end

  describe "Eikogram::Pdf.context" do
    it "memoizes one context per Ractor" do
      first = Eikogram::Pdf.context

      expect(Eikogram::Pdf.context).to be(first)
    end

    it "is a Context" do
      expect(Eikogram::Pdf.context).to be_a(described_class)
    end
  end

  describe "#logger" do
    it "builds a WARN logger from $stderr by default" do
      logger = described_class.new.logger

      expect(logger).to be_a(Logger)
      expect(logger.level).to eq(Logger::WARN)
    end

    it "keeps the logger it was given" do
      logger = Logger.new($stdout)
      context = described_class.new(logger: logger)

      expect(context.logger).to be(logger)
    end

    it "accepts a replacement" do
      context = described_class.new
      context.logger = "replacement"

      expect(context.logger).to eq("replacement")
    end
  end

  describe "#text_shaper" do
    it "defaults to nil and is writable" do
      context = described_class.new

      expect(context.text_shaper).to be_nil
      context.text_shaper = :shaper
      expect(context.text_shaper).to eq(:shaper)
    end
  end

  describe "#registry" do
    it "returns a table that is empty until something registers" do
      expect(described_class.new.registry(:spec_registry)).to eq({})
    end

    it "registers an entry and keeps the table mutable" do
      context = described_class.new
      context.register(:spec_registry, "key", :value)

      expect(context.registry(:spec_registry)).to eq("key" => :value)
    end

    it "seeds a fresh context from the published table" do
      described_class.new.register(:spec_seeded_registry, "key", :value)

      expect(described_class.new.registry(:spec_seeded_registry)).to eq("key" => :value)
    end

    it "publishes the table as shareable content" do
      described_class.new.register(:spec_published_registry, "key", :value)
      published = described_class.published_registry(:spec_published_registry)

      expect(published).to eq("key" => :value)
      expect(Ractor.shareable?(published)).to be(true)
    end

    it "does not publish a value that cannot be isolated" do
      context = described_class.new
      outer = Object.new
      context.register(:spec_unpublishable_registry, "key", -> { outer })

      expect(described_class.published_registry(:spec_unpublishable_registry)).to be_nil
      expect(context.registry(:spec_unpublishable_registry)).to have_key("key")
    end

    it "clears" do
      context = described_class.new
      context.register(:spec_cleared_registry, "key", :value)
      context.clear_registry(:spec_cleared_registry)

      expect(context.registry(:spec_cleared_registry)).to eq({})
      expect(described_class.published_registry(:spec_cleared_registry)).to eq({})
    end
  end

  describe "#ordered_registry" do
    it "appends in registration order" do
      context = described_class.new
      context.register_last(:spec_chain, :first)
      context.register_last(:spec_chain, :second)

      expect(context.ordered_registry(:spec_chain)).to eq(%i[first second])
    end

    it "prepends ahead of the registered entries" do
      context = described_class.new
      context.register_last(:spec_prepend_chain, :first)
      context.register_first(:spec_prepend_chain, :override)

      expect(context.ordered_registry(:spec_prepend_chain)).to eq(%i[override first])
    end

    it "clears" do
      context = described_class.new
      context.register_last(:spec_cleared_chain, :first)
      context.clear_ordered_registry(:spec_cleared_chain)

      expect(context.ordered_registry(:spec_cleared_chain)).to eq([])
    end
  end

  describe "#memo" do
    it "memoizes per context" do
      first = described_class.new
      second = described_class.new
      first.memo(:spec_memo)["key"] = :value

      expect(first.memo(:spec_memo)).to eq("key" => :value)
      expect(second.memo(:spec_memo)).to eq({})
    end
  end

  describe "#mark_loaded / #loaded?" do
    it "records a one-shot flag" do
      context = described_class.new

      expect(context.loaded?(:spec_flag)).to be(false)
      context.mark_loaded(:spec_flag)
      expect(context.loaded?(:spec_flag)).to be(true)
    end
  end

  describe "per-class declarative metadata" do
    it "keeps a field set per class" do
      context = described_class.new
      context.own_fields(owner)[:Pages] = :field

      expect(context.own_fields(owner)).to eq(Pages: :field)
      expect(context.own_fields(Class.new)).to eq({})
    end

    it "keeps an Arlington definition per class" do
      context = described_class.new
      definition = Object.new

      expect(context.arlington_definition(owner)).to be_nil
      context.set_arlington_definition(owner, definition)
      expect(context.arlington_definition(owner)).to be(definition)
    end

    it "keeps the materialized TSV name per class" do
      context = described_class.new

      expect(context.arlington_loaded_name(owner)).to be_nil
      context.set_arlington_loaded_name(owner, "Catalog")
      expect(context.arlington_loaded_name(owner)).to eq("Catalog")
    end
  end
end
