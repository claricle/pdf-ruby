# frozen_string_literal: true

require "spec_helper"
require "stringio"
require "eikogram/pdf/source/helpers"

RSpec.describe Eikogram::Pdf::Source::Parser do
  def parse(src)
    Eikogram::Pdf::Source.parse_string(src)
  end

  it "parses an integer" do
    expect(parse("42")).to eq(42)
  end

  it "parses a real" do
    expect(parse("3.14")).to eq(3.14)
  end

  it "parses a name (decoded)" do
    expect(parse("/Type")).to eq(:Type)
  end

  it "parses a name with #-escapes" do
    expect(parse("/A#42B")).to eq(:ABB)
  end

  it "parses a literal string" do
    expect(parse("(Hello)")).to eq("Hello".b)
  end

  it "parses a hex string" do
    expect(parse("<48656c6c6f>")).to eq("Hello".b)
  end

  it "parses booleans and null" do
    expect(parse("true")).to be(true)
    expect(parse("false")).to be(false)
    expect(parse("null")).to be_nil
  end

  it "parses a Reference" do
    result = parse("5 0 R")
    expect(result).to be_a(Eikogram::Pdf::Model::Reference)
    expect(result.oid).to eq(5)
    expect(result.gen).to eq(0)
  end

  it "parses an empty array" do
    expect(parse("[]")).to eq([])
  end

  it "parses a non-empty array" do
    expect(parse("[1 2 3]")).to eq([1, 2, 3])
  end

  it "parses an empty dict" do
    expect(parse("<<>>")).to eq({})
  end

  it "parses a dict with multiple entries" do
    result = parse("<< /Type /Catalog /Pages 2 0 R /Count 0 >>")
    expect(result).to eq({ Type: :Catalog, Pages: Eikogram::Pdf::Model::Reference.new(2, 0), Count: 0 })
  end

  it "parses a nested dict" do
    result = parse("<< /A << /X 1 >> /B 2 >>")
    expect(result[:A]).to eq({ X: 1 })
    expect(result[:B]).to eq(2)
  end

  it "parses an indirect object" do
    src = "5 0 obj\n<< /Type /Catalog >>\nendobj\n"
    io = StringIO.new(src.b)
    parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(io))
    obj = parser.parse_indirect_object
    expect(obj).to be_a(Eikogram::Pdf::Model::Cos::Dictionary)
    expect(obj.oid).to eq(5)
    expect(obj.gen).to eq(0)
    expect(obj[:Type]).to eq(:Catalog)
  end

  it "parses a stream object" do
    src = "1 0 obj\n<< /Length 5 >>\nstream\nhello\nendstream\nendobj\n"
    io = StringIO.new(src.b)
    parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(io))
    obj = parser.parse_indirect_object
    expect(obj).to be_a(Eikogram::Pdf::Model::Cos::Stream)
    expect(obj.stream).to eq("hello".b)
  end

  it "keeps a payload ending in CR when /Length is exact" do
    # Payload "ab\r" (3 bytes) + the writer's "\n" before "endstream".
    # The tail looks like "\r\n", so a heuristic EOL strip must not
    # eat the CR data byte — trust the exact /Length instead.
    src = "1 0 obj\n<< /Length 3 >>\nstream\nab\r\nendstream\nendobj\n"
    io = StringIO.new(src.b)
    parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(io))
    obj = parser.parse_indirect_object
    expect(obj.stream).to eq("ab\r".b)
  end

  it "strips one \\r\\n when /Length is absent (ambiguous tail)" do
    # Without /Length the "ab\r" + "\n" case is genuinely ambiguous;
    # the reader treats the trailing \r\n as one EOL. Documents that
    # need byte-exact tails must carry a correct /Length.
    src = "1 0 obj\n<< >>\nstream\nab\r\nendstream\nendobj\n"
    io = StringIO.new(src.b)
    parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(io))
    obj = parser.parse_indirect_object
    expect(obj.stream).to eq("ab".b)
  end

  describe "nesting limits" do
    def parser_for(source, limit: 3)
      config = Eikogram::Pdf::Configuration.new("parser.max_nesting_depth" => limit)
      described_class.new(Eikogram::Pdf::Source::Tokenizer.new(StringIO.new(source)), config: config)
    end

    it "rejects 10_000-deep arrays with a positioned parse error" do
      expect { parse(("[" * 10_000) + ("]" * 10_000)) }
        .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/) { |error|
          expect(error.source_position).to eq(101)
        }
    end

    it "rejects 10_000-deep dictionaries with a positioned parse error" do
      expect { parse(("<< /A " * 10_000) + (">>" * 10_000)) }
        .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/) { |error|
          expect(error.source_position).to eq(602)
        }
    end

    it "accepts mixed containers at the configured limit" do
      expect(parser_for("[<< /A [] >>]").parse_value).to eq([{ A: [] }])
    end

    it "counts arrays and dictionaries toward the same limit" do
      expect { parser_for("[<< /A [[]] >>]").parse_value }
        .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/)
    end

    it "applies the limit to the parse_dict entry point" do
      expect { parser_for("<< /A <<>> >>", limit: 1).parse_dict }
        .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/)
    end

    it "uses the document configuration" do
      document = Eikogram::Pdf::Document.new(config: { "parser.max_nesting_depth" => 1 })
      expect { Eikogram::Pdf::Source.parse_string("[[]]", document: document) }
        .to raise_error(Eikogram::Pdf::ParseError, /nesting depth/)
    end

    it "does not accumulate depth across siblings or values" do
      parser = parser_for("[[] []] []", limit: 2)
      expect(parser.parse_value).to eq([[], []])
      expect(parser.parse_value).to eq([])
    end

    it "restores depth after a nesting error" do
      parser = parser_for("[[ []", limit: 1)
      expect { parser.parse_value }.to raise_error(Eikogram::Pdf::ParseError, /nesting depth/)
      expect(parser.parse_value).to eq([])
    end

    it "restores depth after a syntax error" do
      parser = parser_for("[>> []", limit: 1)
      expect { parser.parse_value }.to raise_error(Eikogram::Pdf::SyntaxError)
      expect(parser.parse_value).to eq([])
    end
  end

  describe "declared stream length bounds" do
    it "recovers from an oversized direct /Length by default" do
      source = "1 0 obj\n<< /Length 5000 >>\nstream\nabc\nendstream\nendobj\n"
      parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(StringIO.new(source)))
      expect(parser.parse_indirect_object.stream).to eq("abc".b)
    end

    it "recovers from an oversized indirect /Length with recovery enabled" do
      source = "1 0 obj\n<< /Length 2 0 R >>\nstream\nabc\nendstream\nendobj\n"
      io = StringIO.new(source)
      document = Eikogram::Pdf::Document.new(config: { "source.recover_malformed" => true })
      allow(document).to receive(:object).with(Eikogram::Pdf::Model::Reference.new(2, 0)) do
        io.seek(0)
        Eikogram::Pdf::Model::Object.new(5000)
      end
      parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(io), document: document)
      expect(parser.parse_indirect_object.stream).to eq("abc".b)
    end

    it "rejects an oversized /Length before reading the payload in strict mode" do
      source = "1 0 obj\n<< /Length #{10**100} >>\nstream\nhello\nendstream\nendobj\n"
      io = StringIO.new(source.b)
      config = Eikogram::Pdf::Configuration.new("source.recover_malformed" => false)
      parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(io), config: config)
      allow(io).to receive(:read).and_call_original

      expect { parser.parse_indirect_object }
        .to raise_error(Eikogram::Pdf::SyntaxError, /length exceeds remaining source bytes/) { |error|
          expect(error.source_position).to eq(source.index("hello"))
          expect(io.pos).to eq(source.index("hello"))
        }
      expect(io).not_to have_received(:read)
    end

    it "compares /Length with remaining bytes rather than total source size" do
      source = "%#{'x' * 100}\n1 0 obj\n<< /Length 50 >>\nstream\nhello\nendstream\nendobj\n"
      config = Eikogram::Pdf::Configuration.new("source.recover_malformed" => false)
      parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(StringIO.new(source)), config: config)
      expect { parser.parse_indirect_object }
        .to raise_error(Eikogram::Pdf::SyntaxError, /length exceeds remaining source bytes/)
    end

    it "also bounds an indirect /Length and preserves the payload position" do
      source = "1 0 obj\n<< /Length 2 0 R >>\nstream\nhello\nendstream\nendobj\n"
      io = StringIO.new(source)
      document = Eikogram::Pdf::Document.new(config: { "source.recover_malformed" => false })
      allow(document).to receive(:object).with(Eikogram::Pdf::Model::Reference.new(2, 0)) do
        io.seek(0)
        Eikogram::Pdf::Model::Object.new(10**100)
      end
      parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(io), document: document)
      expect { parser.parse_indirect_object }
        .to raise_error(Eikogram::Pdf::SyntaxError, /length exceeds remaining source bytes/) { |error|
          expect(error.source_position).to eq(source.index("hello"))
        }
    end

    it "keeps recovery for an incorrect /Length within the remaining bytes" do
      source = "1 0 obj\n<< /Length 10 >>\nstream\nhello\nendstream\nendobj\n"
      parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(StringIO.new(source)))
      expect(parser.parse_indirect_object.stream).to eq("hello".b)
    end

    it "resolves a valid indirect /Length before reading the payload" do
      source = "1 0 obj\n<< /Length 2 0 R >>\nstream\nab\r\nendstream\nendobj\n"
      io = StringIO.new(source)
      document = Eikogram::Pdf::Document.new
      allow(document).to receive(:object).with(Eikogram::Pdf::Model::Reference.new(2, 0)) do
        io.seek(0)
        Eikogram::Pdf::Model::Object.new(3)
      end
      parser = described_class.new(Eikogram::Pdf::Source::Tokenizer.new(io), document: document)
      expect(parser.parse_indirect_object.stream).to eq("ab\r".b)
    end
  end
end
