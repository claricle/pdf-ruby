# frozen_string_literal: true

require "spec_helper"
require "stringio"
require_relative "../../support/synthetic_fonts"

RSpec.describe "Font inventory from written PDF fixtures" do
  include SyntheticFonts

  let(:doc) { Eikogram::Pdf::Document.new }
  let!(:page) { doc.pages.add }

  def expect_inventory(name:, subtype:, embedded:, font_program:)
    output = StringIO.new("".b)
    doc.write(io: output)
    parsed = Eikogram::Pdf.parse(output.string)

    entries = Eikogram::Pdf::Task::FontInventory.call(parsed)
    expect(entries.size).to eq(1)
    expect(entries.first.to_h).to include(
      base_font: name, subtype: subtype, embedded: embedded,
      font_program: font_program, page_indices: [0]
    )
  end

  def add_font(fields)
    font = doc.add({ Type: :Font }.merge(fields))
    page[:Resources] = { Font: { F1: font.ref } }
  end

  it "lists standard-14 Helvetica as referenced" do
    doc.fonts.add("Helvetica")

    expect_inventory(name: "Helvetica", subtype: :Type1,
                     embedded: false, font_program: nil)
  end

  it "lists an embedded TrueType program" do
    doc.fonts.add(StringIO.new(ttf_bytes))

    expect_inventory(name: "TestFont-Regular", subtype: :TrueType,
                     embedded: true, font_program: :truetype)
  end

  it "lists an embedded OTF/CFF program after write-time subsetting" do
    font = doc.fonts.add(StringIO.new(otf_bytes))
    page.canvas.text("H", at: [72, 720], font: font, size: 24)

    expect_inventory(name: "TestFont-Regular", subtype: :Type1,
                     embedded: true, font_program: :opentype_cff)
  end

  it "lists a Type0 font with an embedded CIDFontType0C program" do
    # Inventory classifies the stream subtype without interpreting its glyphs.
    program = doc.add({ Subtype: :CIDFontType0C }, type: Eikogram::Pdf::Model::Cos::Stream)
    program.stream = cff_table
    descriptor = doc.add({ Type: :FontDescriptor, FontName: :FixtureCID,
                           FontFile3: program.ref })
    descendant = doc.add({ Type: :Font, Subtype: :CIDFontType0,
                           BaseFont: :FixtureCID, FontDescriptor: descriptor.ref,
                           CIDSystemInfo: { Registry: "Adobe", Ordering: "Identity", Supplement: 0 } })
    add_font(Subtype: :Type0, BaseFont: :FixtureCID, Encoding: :"Identity-H",
             DescendantFonts: [descendant.ref])

    expect_inventory(name: "FixtureCID", subtype: :Type0,
                     embedded: true, font_program: :cid_cff)
  end

  it "lists a Type3 font with PDF glyph procedures as embedded" do
    glyph = doc.add({}, type: Eikogram::Pdf::Model::Cos::Stream)
    glyph.stream = "600 0 0 0 500 700 d1 0 0 500 700 re f\n"
    add_font(Subtype: :Type3, BaseFont: :FixtureType3,
             FontBBox: [0, 0, 500, 700], FontMatrix: [0.001, 0, 0, 0.001, 0, 0],
             CharProcs: { H: glyph.ref }, FirstChar: 72, LastChar: 72, Widths: [600],
             Encoding: { Type: :Encoding, Differences: [72, :H] }, Resources: {})

    expect_inventory(name: "FixtureType3", subtype: :Type3,
                     embedded: true, font_program: :type3)
  end

  it "lists a non-standard font without a font file as referenced" do
    descriptor = doc.add({ Type: :FontDescriptor, FontName: :ExternalFont })
    add_font(Subtype: :TrueType, BaseFont: :ExternalFont, FontDescriptor: descriptor.ref)

    expect_inventory(name: "ExternalFont", subtype: :TrueType,
                     embedded: false, font_program: nil)
  end
end
