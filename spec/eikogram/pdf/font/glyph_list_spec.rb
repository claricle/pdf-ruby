# frozen_string_literal: true

require "spec_helper"

RSpec.describe Eikogram::Pdf::Font::GlyphList do
  describe "the shipped glyphlist" do
    it "keeps every single-letter glyph name as the literal letter" do
      %w[A B C D E F a b c d e f].each do |name|
        expect(described_class[name]).to eq(name)
      end
    end

    it "keeps the digit glyph names as literal digits" do
      expect(described_class["zero"]).to eq("0")
      expect(described_class["eight"]).to eq("8")
    end

    it "keeps literal Unicode values, including whitespace and semicolon glyphs" do
      expect(described_class["space"]).to eq(" ")
      expect(described_class["controlCR"]).to eq("\r")
      expect(described_class["controlLF"]).to eq("\n")
      expect(described_class["controlHT"]).to eq("\t")
      expect(described_class["controlFF"]).to eq("\f")
      expect(described_class["controlVT"]).to eq("\v")
      expect(described_class["semicolon"]).to eq(";")
      expect(described_class["endash"]).to eq("–")
      expect(described_class["fi"]).to eq("ﬁ")
    end
  end

  describe "the format detector" do
    def parse(text)
      described_class.send(:parse, text)
    end

    it "reads Adobe's canonical four-digit codepoint fields as codepoints" do
      table = parse("space;0020\nletter_A;0041\nendash;2013\n")

      expect(table).to eq("space" => " ", "letter_A" => "A", "endash" => "–")
    end

    it "reads a sequence of codepoint fields as one string" do
      expect(parse("f_i;0066 0069")["f_i"]).to eq("fi")
    end

    it "reads supplementary codepoints written with six digits" do
      expect(parse("u1F600;01F600")["u1F600"]).to eq([0x1F600].pack("U"))
    end

    it "treats short hex-looking values as literals" do
      table = parse("B;B\neight;8\nBe;Be\n")

      expect(table).to eq("B" => "B", "eight" => "8", "Be" => "Be")
    end

    it "reads the value verbatim after the first semicolon" do
      table = parse("space; \ncontrolCR;\r\ncontrolLF;\nsemicolon;;\n")

      expect(table).to eq("space" => " ", "controlCR" => "\r", "controlLF" => "\n",
                          "semicolon" => ";")
    end
  end
end
