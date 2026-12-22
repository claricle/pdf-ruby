# frozen_string_literal: true

require "spec_helper"
require "stringio"

RSpec.describe "Font subsetting on write" do
  let(:doc) { Eikogram::Pdf::Document.new.tap { |d| d.pages.add } }

  it "subset_fonts! is called during write" do
    font = doc.fonts.add("Helvetica")
    doc.fonts.encode_text("Hi", font)

    # Should not raise — subset_fonts! handles standard fonts gracefully
    io = StringIO.new
    expect { doc.write(io: io) }.not_to raise_error
  end

  it "does not subset when no codepoints used" do
    font = doc.fonts.add("Helvetica")
    # No text drawn — used_codepoints is empty
    expect(doc.fonts.used_codepoints(font)).to be_empty

    io = StringIO.new
    doc.write(io: io)
    # Should complete without error
  end

  it "tracks font streams for TrueType fonts" do
    ttf_data = "\u0000\u0001\u0000\u0000#{"\x00" * 200}"
    io = StringIO.new(ttf_data)
    font = doc.fonts.add(io)

    # The font stream should be tracked internally
    streams = doc.fonts.instance_variable_get(:@font_streams)
    expect(streams).to have_key(font)
  end

  it "does not track standard fonts for subsetting" do
    font = doc.fonts.add("Courier")
    streams = doc.fonts.instance_variable_get(:@font_streams)
    expect(streams).not_to have_key(font)
  end

  context "with a TrueType font program" do
    let(:ttf_data) do
      # Three empty glyphs, with H mapped to gid 1: subsetting must
      # retain .notdef and H while removing the unused third glyph.
      head = "\x00".b * 54
      head[18, 2] = [1000].pack("n")
      hhea = "\x00".b * 36
      hhea[34, 2] = [3].pack("n")
      map = Array.new(256, 0)
      map[0x48] = 1
      cmap = [0, 1, 3, 1, 12].pack("n4N") +
        [0, 262, 0].pack("n3") + map.pack("C256")

      Eikogram::Pdf::Font::Sfnt.rebuild("\x00\x01\x00\x00".b, {
        "head" => head, "hhea" => hhea,
        "maxp" => [0x00010000, 3].pack("Nn") + ("\x00".b * 26),
        "hmtx" => [500, 0, 500, 0, 500, 0].pack("n6"),
        "loca" => [0, 6, 12, 18].pack("n4"),
        "glyf" => "\x00".b * 36, "cmap" => cmap
      })
    end
    let(:font) { doc.fonts.add(StringIO.new(ttf_data)) }

    def written_font_stream
      resource = font
      font_ref = doc.pages.pages_root.value[:Resources][:Font][resource]
      io = StringIO.new
      doc.write(io: io)
      back = Eikogram::Pdf.parse(io.string)
      descriptor = back.object(back.object(font_ref).value[:FontDescriptor])
      back.object(descriptor.value[:FontFile2])
    end

    it "writes Length1 as the decoded subset size" do
      doc.pages.first.canvas.text("H", at: [72, 720], font: font, size: 24)
      stream = written_font_stream
      subset = stream.decoded_stream

      expect(subset.bytesize).to be < ttf_data.bytesize
      expect(Eikogram::Pdf::Font::TrueType::File.new(subset).num_glyphs).to eq(2)
      expect(stream.value[:Length1]).to eq(subset.bytesize)
    end

    it "keeps Length1 and the full program when the font is unused" do
      stream = written_font_stream

      expect(stream.decoded_stream).to eq(ttf_data)
      expect(stream.value[:Length1]).to eq(ttf_data.bytesize)
    end
  end
end

RSpec.describe "Multi-stop gradient support" do
  let(:doc) { Eikogram::Pdf::Document.new.tap { |d| d.pages.add } }

  it "creates 2-stop gradient with Type 2 function" do
    name = doc.shadings.add_axial(
      from: [0, 0], to: [100, 0],
      stops: [[0.0, [:rgb, 1, 0, 0]], [1.0, [:rgb, 0, 0, 1]]]
    )
    ref = doc.pages.pages_root.value[:Resources][:Shading][name]
    shading = doc.object(ref)
    func_ref = shading[:Function]
    func = doc.object(func_ref)
    expect(func[:FunctionType]).to eq(2)
  end

  it "creates 3-stop gradient with Type 3 stitching function" do
    name = doc.shadings.add_axial(
      from: [0, 0], to: [100, 0],
      stops: [
        [0.0, [:rgb, 1, 0, 0]],
        [0.5, [:rgb, 0, 1, 0]],
        [1.0, [:rgb, 0, 0, 1]],
      ]
    )
    ref = doc.pages.pages_root.value[:Resources][:Shading][name]
    shading = doc.object(ref)
    func_ref = shading[:Function]
    func = doc.object(func_ref)
    expect(func[:FunctionType]).to eq(3)
    expect(func[:Functions]).to be_an(Array)
    expect(func[:Functions].length).to eq(2)
    bounds = func[:Bounds].is_a?(Eikogram::Pdf::Model::PdfArray) ? func[:Bounds].value : func[:Bounds]
    expect(bounds).to eq([0.5])
  end

  it "creates 4-stop gradient with 3 sub-functions" do
    name = doc.shadings.add_axial(
      from: [0, 0], to: [100, 0],
      stops: [
        [0.0, [:rgb, 0, 0, 0]],
        [0.33, [:rgb, 1, 0, 0]],
        [0.66, [:rgb, 0, 1, 0]],
        [1.0, [:rgb, 0, 0, 1]],
      ]
    )
    ref = doc.pages.pages_root.value[:Resources][:Shading][name]
    shading = doc.object(ref)
    func_ref = shading[:Function]
    func = doc.object(func_ref)
    expect(func[:FunctionType]).to eq(3)
    expect(func[:Functions].length).to eq(3)
    bounds = func[:Bounds].is_a?(Eikogram::Pdf::Model::PdfArray) ? func[:Bounds].value : func[:Bounds]
    expect(bounds.length).to eq(2)
  end

  it "multi-stop radial gradient" do
    name = doc.shadings.add_radial(
      from: [50, 50, 0], to: [50, 50, 100],
      stops: [
        [0.0, [:gray, 0]],
        [0.5, [:gray, 0.5]],
        [1.0, [:gray, 1]],
      ]
    )
    ref = doc.pages.pages_root.value[:Resources][:Shading][name]
    shading = doc.object(ref)
    func_ref = shading[:Function]
    func = doc.object(func_ref)
    expect(func[:FunctionType]).to eq(3)
  end
end
