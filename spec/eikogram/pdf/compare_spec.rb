# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe Eikogram::Pdf::Compare do
  let(:doc_a) do
    Eikogram::Pdf::Document.new.tap do |doc|
      font = doc.fonts.add("Helvetica")
      doc.pages.add.canvas.text("Hello, World!", at: [72, 720], font: font, size: 12)
    end
  end

  let(:doc_a_copy) do
    Eikogram::Pdf::Document.new.tap do |doc|
      font = doc.fonts.add("Helvetica")
      doc.pages.add.canvas.text("Hello, World!", at: [72, 720], font: font, size: 12)
    end
  end

  let(:doc_b) do
    Eikogram::Pdf::Document.new.tap do |doc|
      font = doc.fonts.add("Helvetica")
      doc.pages.add.canvas.text("Goodbye, World!", at: [72, 720], font: font, size: 12)
    end
  end

  describe ".compare" do
    it "returns a Report" do
      report = described_class.compare(doc_a, doc_a_copy)
      expect(report).to be_a(Eikogram::Pdf::Compare::Report)
    end

    it "reports equivalence for identical docs" do
      report = described_class.compare(doc_a, doc_a_copy)
      expect(report.equivalent?).to be true
    end

    it "detects text differences" do
      report = described_class.compare(doc_a, doc_b)
      expect(report.equivalent?).to be false
      expect(report.per_page_text_diffs).not_to be_empty
    end

    it "reports page count delta" do
      doc_two_pages = Eikogram::Pdf::Document.new.tap do |doc|
        doc.pages.add
        doc.pages.add
      end
      doc_one_page = Eikogram::Pdf::Document.new.tap { |d| d.pages.add }

      report = described_class.compare(doc_one_page, doc_two_pages)
      expect(report.page_count_delta).to eq(1)
    end
  end

  describe "font comparison" do
    def font_resource(doc, name, program)
      font = doc.add({ Type: :Font, Subtype: :Type1, BaseFont: name })
      if program
        stream = doc.add({ Subtype: :Type1C }, type: Eikogram::Pdf::Model::Cos::Stream)
        stream.stream = "font program bytes"
        key = program == :cff ? :FontFile3 : :FontFile2
        font[:FontDescriptor] = doc.add({ Type: :FontDescriptor, key => stream.ref }).ref
      end
      font.ref
    end

    def font_pdf(name, program: nil, programs: [program])
      doc = Eikogram::Pdf::Document.new
      fonts = programs.each_with_index.to_h do |kind, index|
        [:"F#{index}", font_resource(doc, name, kind)]
      end
      doc.pages.add[:Resources] = { Font: fonts }
      # Unused indirect fonts must not appear in the resource inventory.
      doc.add({ Type: :Font, Subtype: :Type1, BaseFont: :Unused })
      io = StringIO.new
      doc.write(io: io)
      io.string
    end

    it "reports embedding lost from one of two fonts with the same name" do
      left = font_pdf(:Dup, programs: [:cff, nil])
      right = font_pdf(:Dup, programs: [nil, nil])
      report = described_class.compare(left, right)

      expect(report.font_diff[:changed]).to eq([
                                                 { font: "Dup", left: { embedded: true, program: :cff },
                                                   right: { embedded: false, program: nil } },
                                               ])
      expect(report.equivalent?).to be false
      expect(report.summary).to include("font_changes=1")
    end

    it "ignores resource order for fonts with the same name" do
      left = font_pdf(:Dup, programs: [:cff, nil])
      right = font_pdf(:Dup, programs: [nil, :cff])
      report = described_class.compare(left, right)

      expect(report.font_diff).to eq(added: [], removed: [], common: ["Dup"], changed: [])
      expect(report.equivalent?).to be true
    end

    it "counts an unpaired same-name font as removed or added" do
      both = font_pdf(:Dup, programs: [:cff, nil])
      single = font_pdf(:Dup)

      expect(described_class.compare(both, single).font_diff).to eq(
        added: [], removed: ["Dup"], common: ["Dup"], changed: []
      )
      expect(described_class.compare(single, both).font_diff).to eq(
        added: ["Dup"], removed: [], common: ["Dup"], changed: []
      )
    end

    it "reports embedding lost for the same base font" do
      left = font_pdf(:"ABCDEF+Example", program: :cff)
      right = font_pdf(:Example)
      report = described_class.compare(left, right)

      expect(report.font_diff).to eq(
        added: [], removed: [], common: ["Example"],
        changed: [{ font: "Example",
                    left: { embedded: true, program: :cff },
                    right: { embedded: false, program: nil } }]
      )
      expect(report.equivalent?).to be false
      expect(report.summary).to include("DIFFERENT", "font_changes=1")
    end

    it "reports a font program change with embedding preserved" do
      left = font_pdf(:"ABCDEF+Example", program: :cff)
      right = font_pdf(:"GHIJKL+Example", program: :truetype)
      report = described_class.compare(left, right)

      expect(report.font_diff).to eq(
        added: [], removed: [], common: ["Example"],
        changed: [{ font: "Example",
                    left: { embedded: true, program: :cff },
                    right: { embedded: true, program: :truetype } }]
      )
      expect(report.equivalent?).to be false
      expect(report.summary).to include("DIFFERENT", "font_changes=1")
    end

    it "ignores subset tag changes when the font properties match" do
      left = font_pdf(:"ABCDEF+Example", program: :cff)
      right = font_pdf(:"GHIJKL+Example", program: :cff)
      report = described_class.compare(left, right)

      expect(report.font_diff).to eq(added: [], removed: [], common: ["Example"], changed: [])
      expect(report.equivalent?).to be true
      expect(report.summary).to include("font_changes=0")
    end

    it "reports added and removed base font names" do
      report = described_class.compare(font_pdf(:"ABCDEF+First"), font_pdf(:Second))

      expect(report.font_diff).to eq(added: ["Second"], removed: ["First"], common: [], changed: [])
      expect(report.equivalent?).to be false
      expect(report.summary).to include("font_changes=2")
    end
  end

  describe ".equivalent?" do
    it "returns true for identical docs" do
      expect(described_class.equivalent?(doc_a, doc_a_copy)).to be true
    end

    it "returns false for different docs" do
      expect(described_class.equivalent?(doc_a, doc_b)).to be false
    end
  end

  describe "accepts bytes" do
    it "compares from raw PDF bytes" do
      io_a = StringIO.new
      doc_a.write(io: io_a)
      io_b = StringIO.new
      doc_b.write(io: io_b)

      report = described_class.compare(io_a.string, io_b.string)
      expect(report.equivalent?).to be false
    end
  end

  describe "Report" do
    it "has a similarity score" do
      report = described_class.compare(doc_a, doc_b)
      expect(report.similarity).to be_a(Float)
      expect(report.similarity).to be > 0.0
      expect(report.similarity).to be <= 1.0
    end

    it "has a summary string" do
      report = described_class.compare(doc_a, doc_b)
      expect(report.summary).to include("DIFFERENT")
    end

    it "reports font differences" do
      doc_with_times = Eikogram::Pdf::Document.new.tap do |doc|
        font = doc.fonts.add("Times-Roman")
        doc.pages.add.canvas.text("Test", at: [72, 720], font: font, size: 12)
      end

      report = described_class.compare(doc_a, doc_with_times)
      added = report.font_diff[:added]
      removed = report.font_diff[:removed]
      expect(added + removed).not_to be_empty
    end

    it "detects metadata differences" do
      doc_a.metadata.title = "Document A"
      doc_b.metadata.title = "Document B"

      report = described_class.compare(doc_a, doc_b)
      expect(report.metadata_diff).not_to be_empty
    end

    it "serialises to hash" do
      report = described_class.compare(doc_a, doc_b)
      h = report.to_h
      expect(h).to include(:equivalent, :similarity, :page_count_delta)
    end
  end

  describe "colour space and XObject comparison" do
    def resources_pdf(color_spaces: nil, image: nil)
      doc = Eikogram::Pdf::Document.new
      resources = {}
      resources[:ColorSpace] = color_spaces.call(doc) if color_spaces
      if image
        stream = doc.add({ Type: :XObject, Subtype: :Image, Width: 4, Height: 2,
                           ColorSpace: :DeviceRGB, BitsPerComponent: 8 }.merge(image),
                         type: Eikogram::Pdf::Model::Cos::Stream)
        stream.stream = "x" * 24
        resources[:XObject] = { Im0: stream.ref }
      end
      doc.pages.add[:Resources] = resources
      io = StringIO.new
      doc.write(io: io)
      io.string
    end

    def icc(components, **fields)
      lambda do |doc|
        profile = doc.add({ N: components }.merge(fields), type: Eikogram::Pdf::Model::Cos::Stream)
        profile.stream = "profile"
        { Cs0: [:ICCBased, profile.ref] }
      end
    end

    it "reports a changed ICC colour space" do
      left = resources_pdf(color_spaces: icc(3))
      right = resources_pdf(color_spaces: icc(4, Alternate: :DeviceCMYK))
      report = described_class.compare(left, right)

      expect(report.color_space_diff).to include(added: [], removed: [], common: ["Cs0"])
      change = report.color_space_diff[:changed].first
      expect(change).to include(color_space: "Cs0")
      expect(change[:left]).to include(family: :ICCBased, icc_n: 3, alternate: nil)
      expect(change[:right]).to include(family: :ICCBased, icc_n: 4, alternate: :DeviceCMYK)
      expect(report.equivalent?).to be(false)
      expect(report.summary).to include("DIFFERENT", "color_space_changes=1")
    end

    it "reports added and removed colour spaces" do
      left = resources_pdf(color_spaces: ->(_doc) { { Old: :DeviceGray } })
      right = resources_pdf(color_spaces: ->(_doc) { { New: :DeviceRGB } })
      report = described_class.compare(left, right)

      expect(report.color_space_diff).to include(added: ["New"], removed: ["Old"], changed: [])
      expect(report.equivalent?).to be(false)
    end

    it "reports a changed image filter" do
      left = resources_pdf(image: {})
      right = resources_pdf(image: { Filter: :FlateDecode })
      report = described_class.compare(left, right)

      expect(report.xobject_diff[:common]).to eq(["Image 4x2"])
      change = report.xobject_diff[:changed].first
      expect(change).to include(xobject: "Image 4x2")
      expect(change[:left]).to include(filters: [])
      expect(change[:right]).to include(filters: [:FlateDecode])
      expect(report.equivalent?).to be(false)
      expect(report.summary).to include("xobject_changes=1")
    end

    it "reports a resized image as removed and added" do
      report = described_class.compare(resources_pdf(image: {}), resources_pdf(image: { Width: 8 }))

      expect(report.xobject_diff).to include(added: ["Image 8x2"], removed: ["Image 4x2"], changed: [])
    end

    it "reports nothing for identical documents" do
      pdf = resources_pdf(color_spaces: icc(3), image: { Filter: :FlateDecode })
      report = described_class.compare(pdf, pdf.dup)

      expect(report.color_space_diff).to eq(added: [], removed: [], common: ["Cs0"], changed: [])
      expect(report.xobject_diff).to eq(added: [], removed: [], common: ["Image 4x2"], changed: [])
      expect(report.summary).to include("color_space_changes=0", "xobject_changes=0")
      expect(report.to_h).to include(:color_space_diff, :xobject_diff)
    end
  end

  describe "outline comparison" do
    it "detects added bookmarks" do
      doc_without = Eikogram::Pdf::Document.new.tap { |d| d.pages.add }
      doc_with = Eikogram::Pdf::Document.new.tap do |doc|
        doc.pages.add
        doc.outline.add("Chapter 1")
        doc.outline.build!
      end

      report = described_class.compare(doc_without, doc_with)
      expect(report.outline_diff[:added]).to include("Chapter 1")
    end
  end
end
