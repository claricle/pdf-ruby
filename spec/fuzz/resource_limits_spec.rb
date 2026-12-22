# frozen_string_literal: true

require "spec_helper"
require "timeout"
require "zlib"

RSpec.describe "PDF reader resource limits" do
  around do |example|
    Timeout.timeout(5) { example.run }
  end

  def parser(source, config = {})
    Eikogram::Pdf::Source::Parser.new(
      Eikogram::Pdf::Source::Tokenizer.new(StringIO.new(source)),
      config: Eikogram::Pdf::Configuration.new(config)
    )
  end

  describe "container depth" do
    it "accepts mixed containers at the configured limit" do
      expect(parser("[<< /A [] >>]", "parser.max_nesting_depth" => 3).parse_value)
        .to eq([{ A: [] }])
    end

    ["[[[[]]]]", "<< /A << /A << /A <<>> >> >> >>"].each do |source|
      it "rejects a container beyond a reduced depth limit: #{source}" do
        expect { parser(source, "parser.max_nesting_depth" => 3).parse_value }
          .to raise_error(Eikogram::Pdf::ParseError::NestingDepthExceeded)
      end
    end
  end

  describe "declared stream length" do
    let(:source) { "1 0 obj\n<< /Length 999999999999 >>\nstream\nhello\nendstream\nendobj\n" }

    it "recovers the actual payload without allocating the declared length" do
      expect(parser(source).parse_indirect_object.stream).to eq("hello")
    end

    it "rejects the same declaration in strict mode" do
      expect { parser(source, "source.recover_malformed" => false).parse_indirect_object }
        .to raise_error(Eikogram::Pdf::SyntaxError::StreamLengthExceeded)
    end
  end

  describe "xref cycle handling" do
    let(:source) do
      "%PDF-1.7\nxref\n0 1\n0000000000 65535 f \n" \
        "trailer\n<< /Size 1 /Prev 9 >>\nstartxref\n9\n%%EOF\n"
    end

    it "retains only the already-read revision in recovery mode" do
      expect(Eikogram::Pdf.parse(source).revision_count).to eq(1)
    end

    it "reports the repeated offset in strict mode" do
      expect { Eikogram::Pdf.parse(source, config: { "source.recover_malformed" => false }) }
        .to raise_error(Eikogram::Pdf::ParseError, /cyclic xref/) { |error|
          expect(error.source_position).to eq(9)
        }
    end
  end

  describe "aggregate page content limits" do
    let(:content) { "q\nQ\n".b }
    let(:pdf) do
      document = Eikogram::Pdf::Document.new
      page = document.pages.add
      stream = document.add({ Filter: :FlateDecode }, type: Eikogram::Pdf::Model::Cos::Stream)
      stream.stream = Zlib::Deflate.deflate(content)
      page.value[:Contents] = [stream.ref, stream.ref, stream.ref]
      output = StringIO.new("".b)
      document.write(io: output)
      output.string
    end

    def page_with_limit(limit)
      Eikogram::Pdf.parse(pdf, config: { "filter.max_decoded_bytes" => limit }).pages.first
    end

    it "preserves repeated streams at the exact page limit" do
      expect(page_with_limit(3 * content.bytesize).decoded_content).to eq(content * 3)
    end

    it "rejects the first over-budget reference before decoding the next one" do
      page = page_with_limit((2 * content.bytesize) - 1)
      stream = page.document.resolve(page.value[:Contents].first)
      allow(stream).to receive(:decoded_stream).and_call_original

      expect { page.decoded_content }.to raise_error(Eikogram::Pdf::FilterError, /page content.*decoded byte limit/i)
      expect(stream).to have_received(:decoded_stream).twice
    end
  end

  describe "FlateDecode page predictors" do
    let(:up_row) { { Predictor: 12, Columns: 3 } }

    def decoded_page(parms)
      document = Eikogram::Pdf::Document.new
      page = document.pages.add
      stream = document.add({ Filter: :FlateDecode, DecodeParms: parms }, type: Eikogram::Pdf::Model::Cos::Stream)
      stream.stream = Zlib::Deflate.deflate("\x02abc".b)
      page.value[:Contents] = stream.ref
      output = StringIO.new("".b)
      document.write(io: output)
      Eikogram::Pdf.parse(output.string).pages.first.decoded_content
    end

    it "decodes a three-column Up row with default colors and bit depth" do
      expect(decoded_page(up_row)).to eq("abc".b)
    end

    [[:Columns, -5], [:Columns, "x"], [:Colors, 0], [:BitsPerComponent, "x"]].each do |key, value|
      it "reports /#{key} #{value.inspect} as a FlateDecode error" do
        parms = up_row.merge(key => value)
        expect { decoded_page(parms) }.to raise_error(Eikogram::Pdf::FilterError, %r{/#{key}}) do |error|
          expect(error.filter_name).to eq("FlateDecode")
        end
      end
    end
  end

  describe "FlateDecode output limits" do
    # Small, low-compression data exercises the guard without an expansion bomb.
    let(:raw) { Random.new(139).bytes(32 * 1024) }
    let(:encoded) { Zlib::Deflate.deflate(raw) }

    def decode(bytes, limit:)
      document = Eikogram::Pdf::Document.new(config: { "filter.max_decoded_bytes" => limit })
      Eikogram::Pdf::Filter::FlateDecode.decoder(bytes, nil, document)
    end

    it "returns all bytes at the exact limit" do
      expect(decode(encoded, limit: raw.bytesize)).to eq(raw)
    end

    it "rejects one byte over the limit with filter metadata" do
      expect { decode(encoded, limit: raw.bytesize - 1) }
        .to raise_error(Eikogram::Pdf::FilterError, /decoded byte limit/) { |error|
          expect(error.filter_name).to eq("FlateDecode")
        }
    end

    it "stops before producing all output and closes the inflater on rejection" do
      inflater = Zlib::Inflate.new
      produced = nil
      allow(Zlib::Inflate).to receive(:new).and_return(inflater)
      allow(inflater).to receive(:close).and_wrap_original do |original|
        produced = inflater.total_out
        original.call
      end

      expect { decode(encoded, limit: 0) }.to raise_error(Eikogram::Pdf::FilterError, /decoded byte limit/)
      expect(produced).to be < raw.bytesize
      expect(inflater).to be_closed
    ensure
      inflater.close unless inflater.closed?
    end

    it "applies the document limit through the stream filter pipeline" do
      document = Eikogram::Pdf::Document.new(config: { "filter.max_decoded_bytes" => 1024 })
      stream = Eikogram::Pdf::Model::Cos::Stream.new(
        { Filter: :FlateDecode }, stream: encoded, document: document
      )
      expect { stream.decoded_stream }.to raise_error(Eikogram::Pdf::FilterError, /decoded byte limit/)
    end

    it "has a finite default for documentless decoding" do
      expect(Eikogram::Pdf::Configuration::DEFAULTS.fetch("filter.max_decoded_bytes"))
        .to eq(64 * 1024 * 1024)
      expect(Eikogram::Pdf::Filter::FlateDecode.decoder(encoded, nil, nil)).to eq(raw)
    end

    it "permits an empty stream with a zero limit" do
      expect(decode(Zlib::Deflate.deflate(""), limit: 0)).to eq("")
    end

    it "rejects nonempty output with a zero limit" do
      expect { decode(Zlib::Deflate.deflate("a"), limit: 0) }
        .to raise_error(Eikogram::Pdf::FilterError, /decoded byte limit/)
    end

    it "keeps a truncated compressed stream a typed failure" do
      expect { decode(encoded.byteslice(0...-2), limit: raw.bytesize) }
        .to raise_error(Eikogram::Pdf::FilterError, /inflate failed/)
    end

    it "ignores bytes after the completed zlib stream as before" do
      expect(decode("#{encoded}trailing", limit: raw.bytesize)).to eq(raw)
    end

    [nil, -1, 1.5, "1024"].each do |limit|
      it "rejects an invalid limit #{limit.inspect} as a typed filter error" do
        expect { decode(encoded, limit: limit) }
          .to raise_error(Eikogram::Pdf::FilterError, /non-negative integer/)
      end
    end
  end
end
