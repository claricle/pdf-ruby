# frozen_string_literal: true

require "spec_helper"
require "stringio"
require_relative "../../support/synthetic_fonts"

RSpec.describe "OTF (CFF) font embedding" do
  # Issue #62 regression coverage. OTF fonts with CFF outlines (OTTO
  # magic) used to be embedded as /Subtype /TrueType via /FontFile2;
  # s9.9 requires /Subtype /Type1 with /FontFile3 (the OpenType/CFF
  # program), which is what InDesign emits for the same input. The
  # fix landed in d31fcf6; the existing specs covered the magic-byte
  # classification with a stub string and left the end-to-end path
  # to a spec that skips unless a system OTF exists — i.e. it never
  # ran on CI. These specs synthesise a well-formed minimal OTF
  # (real sfnt directory + CFF table + cmap + name table) so the
  # classification, embedding and write-time CFF subsetting are all
  # pinned deterministically on every machine.

  include SyntheticFonts

  def font_dict_for(doc, resource)
    ref = doc.pages.pages_root.value[:Resources][:Font][resource]
    doc.object(ref)
  end

  def descriptor_for(doc, font_dict)
    doc.object(font_dict.value[:FontDescriptor])
  end

  it "embeds an unused OTF as Type1 with a full FontFile3/OpenType stream" do
    doc = Eikogram::Pdf::Document.new
    doc.pages.add
    resource = doc.fonts.add(StringIO.new(otf_bytes))

    font_dict = font_dict_for(doc, resource)
    expect(font_dict.value[:Subtype]).to eq(:Type1)

    descriptor = descriptor_for(doc, font_dict)
    expect(descriptor.value.key?(:FontFile3)).to be(true)
    expect(descriptor.value.key?(:FontFile2)).to be(false)

    stream = doc.object(descriptor.value[:FontFile3])
    expect(stream.value[:Subtype]).to eq(:OpenType)
    expect(stream.value[:Length1]).to eq(otf_bytes.bytesize)
    expect(stream.stream).to eq(otf_bytes) # unused: full program kept
  end

  it "subsets the FontFile3 CFF program at write time" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add(StringIO.new(otf_bytes))
    doc.pages.add.canvas.text("H", at: [72, 720], font: font, size: 24)

    io = StringIO.new
    doc.write(io: io)

    written = doc.object(descriptor_for(doc, font_dict_for(doc, font)).value[:FontFile3])
    subset = written.stream

    expect(subset.bytesize).to be < otf_bytes.bytesize
    version, = Eikogram::Pdf::Font::Sfnt.parse_directory(subset)
    expect(version).to eq("OTTO".b)
    cff = Eikogram::Pdf::Font::CFF::File.new(Eikogram::Pdf::Font::Sfnt.table_bytes(subset, "CFF "))
    expect(cff.num_glyphs).to eq(2) # .notdef + the one used glyph
    expect(written.value[:Subtype]).to eq(:OpenType)
    expect(written.value[:Length]).to eq(subset.bytesize)
    expect(written.value[:Length1]).to eq(subset.bytesize)
  end

  it "writes no FontFile2 anywhere for a CFF font" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add(StringIO.new(otf_bytes))
    doc.pages.add.canvas.text("H", at: [72, 720], font: font, size: 24)

    io = StringIO.new
    doc.write(io: io)
    expect(io.string).not_to include("FontFile2")
  end

  it "round-trips: the written OTF parses back as a Type1 font" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add(StringIO.new(otf_bytes))
    doc.pages.add.canvas.text("H", at: [72, 720], font: font, size: 24)

    io = StringIO.new
    doc.write(io: io)
    back = Eikogram::Pdf.parse(io.string)

    resources = back.pages.first.resources
    resources = resources.value if resources.respond_to?(:value)
    fonts_map = resources[:Font]
    fonts_map = back.object(fonts_map) if fonts_map.is_a?(Eikogram::Pdf::Model::Reference)
    fonts_map = fonts_map.value if fonts_map.respond_to?(:value)
    font_dict = back.object(fonts_map.values.first)

    expect(font_dict.value[:Subtype]).to eq(:Type1)
    expect(font_dict.value[:BaseFont].to_s).to match(/\A[A-Z]{6}\+TestFont-Regular\z/)
    desc = back.object(font_dict.value[:FontDescriptor])
    stream = back.object(desc.value[:FontFile3])
    expect(stream.value[:Subtype]).to eq(:OpenType)
    expect(stream.value[:Length1]).to eq(stream.decoded_stream.bytesize)
  end

  it "still embeds true TrueType fonts via FontFile2" do
    doc = Eikogram::Pdf::Document.new
    doc.pages.add
    resource = doc.fonts.add(StringIO.new(ttf_bytes))

    font_dict = font_dict_for(doc, resource)
    expect(font_dict.value[:Subtype]).to eq(:TrueType)
    descriptor = descriptor_for(doc, font_dict)
    expect(descriptor.value.key?(:FontFile2)).to be(true)
    expect(descriptor.value.key?(:FontFile3)).to be(false)
  end
end
