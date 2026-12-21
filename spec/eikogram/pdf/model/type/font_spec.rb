# frozen_string_literal: true

require "spec_helper"
require "zlib"

RSpec.describe Eikogram::Pdf::Model::Type::Font do
  let(:doc) { Eikogram::Pdf::Document.new }

  def build_font(subtype, descriptor = nil)
    dict = { Type: :Font, Subtype: subtype }
    dict[:FontDescriptor] = descriptor.ref if descriptor
    doc.add(dict, type: described_class)
  end

  def composite_font(descendant)
    doc.add({ Type: :Font, Subtype: :Type0,
              DescendantFonts: [descendant.ref] },
            type: Eikogram::Pdf::Model::Type::FontType0)
  end

  [
    [:FontFile, nil, "type1", :type1, :Type1, :CIDFontType0],
    [:FontFile2, nil, "truetype", :truetype, :TrueType, :CIDFontType2],
    [:FontFile3, :Type1C, "cff", :cff, :Type1, :CIDFontType0],
    [:FontFile3, :CIDFontType0C, "cid cff", :cid_cff, :Type1, :CIDFontType0],
    [:FontFile3, :OpenType, "OTTO", :opentype_cff, :Type1, :CIDFontType0],
    [:FontFile3, :OpenType, "\x00\x01\x00\x00", :opentype_truetype, :TrueType, :CIDFontType2],
    [:FontFile3, :OpenType, "true", :opentype_truetype, :TrueType, :CIDFontType2],
  ].each do |key, stream_subtype, magic, program, subtype, cid_subtype|
    context "with #{key} /#{stream_subtype} and #{magic.inspect} bytes" do
      let(:descriptor) do
        stream = doc.add({ Filter: :FlateDecode }, type: Eikogram::Pdf::Model::Cos::Stream)
        stream[:Subtype] = stream_subtype if stream_subtype
        stream.stream = Zlib::Deflate.deflate("#{magic}font data".b)
        doc.add({ Type: :FontDescriptor, key => stream.ref })
      end

      it "identifies the embedded program in a simple font" do
        font = build_font(subtype, descriptor)
        expect(font.embedded?).to be true
        expect(font.font_program).to eq(program)
      end

      it "identifies the embedded program in a Type0 descendant" do
        font = composite_font(build_font(cid_subtype, descriptor))
        expect(font.embedded?).to be true
        expect(font.font_program).to eq(program)
      end
    end
  end

  it "treats Type3 glyph procedures as embedded" do
    glyph = doc.add({}, type: Eikogram::Pdf::Model::Cos::Stream)
    glyph.stream = "500 0 d0"
    font = doc.add({ Type: :Font, Subtype: :Type3, CharProcs: { A: glyph.ref } },
                   type: Eikogram::Pdf::Model::Type::FontType3)
    expect(font.embedded?).to be true
    expect(font.font_program).to eq(:type3)
  end

  [:Type1, :TrueType, :Type0].each do |subtype|
    it "reports no program for #{subtype} without a descriptor" do
      font = build_font(subtype)
      expect(font.embedded?).to be false
      expect(font.font_program).to be_nil
    end
  end

  it "reports no program for a descriptor without font files" do
    font = build_font(:Type1, doc.add({ Type: :FontDescriptor }))
    expect(font.embedded?).to be false
    expect(font.font_program).to be_nil
  end

  it "reports no program for an unembedded Type0 descendant" do
    descendant = build_font(:CIDFontType2, doc.add({ Type: :FontDescriptor }))
    font = composite_font(descendant)
    expect(font.embedded?).to be false
    expect(font.font_program).to be_nil
  end

  it "reports no program when a Type0 descendant has no descriptor" do
    font = composite_font(build_font(:CIDFontType0))
    expect(font.embedded?).to be false
    expect(font.font_program).to be_nil
  end
end
