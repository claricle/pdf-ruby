# frozen_string_literal: true

require "spec_helper"
require "json_schemer"
require "lens_core"
require "open3"
require "timeout"
require "zlib"

RSpec.describe Eikogram::Pdf::Lens do
  let(:document) do
    Eikogram::Pdf::Document.new.tap { |doc| doc.pages.add }
  end
  let(:pdf) do
    StringIO.new("".b).tap { |io| document.write(io: io) }.string
  end
  let(:schema) { JSONSchemer.schema(JSON.parse(File.read(LensCore::Schema::PATH))) }

  def validate_schema(report)
    json = LensCore::Renderers::Json.render(report)
    expect(schema.validate(JSON.parse(json)).to_a).to eq([])
  end

  def object_stream_pdf(page_value, compress:)
    # Put another object before the page so its body offset is nonzero.
    prefix = "<< /Example true >>\n"
    header = "6 0 3 #{prefix.bytesize} "
    body = "#{prefix}<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Bad #{page_value} >>"
    payload = header + body
    payload = Zlib::Deflate.deflate(payload) if compress
    filter = compress ? "/Filter /FlateDecode " : ""
    bytes = +"%PDF-1.5\n".b
    offsets = {}
    {
      1 => "<< /Type /Catalog /Pages 2 0 R >>",
      2 => "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
      4 => "<< /Type /ObjStm /N 2 /First #{header.bytesize} #{filter}/Length #{payload.bytesize} >>\nstream\n#{payload}\nendstream",
    }.each do |oid, value|
      offsets[oid] = bytes.bytesize
      bytes << "#{oid} 0 obj\n#{value}\nendobj\n"
    end
    offsets[5] = bytes.bytesize
    entries = [[0, 0, 65_535], [1, offsets[1], 0], [1, offsets[2], 0],
               [2, 4, 1], [1, offsets[4], 0], [1, offsets[5], 0], [2, 4, 0]]
    xref = entries.map { |entry| entry.pack("CNn") }.join
    bytes << "5 0 obj\n<< /Type /XRef /Size 7 /Root 1 0 R /W [1 4 2] /Length #{xref.bytesize} >>\nstream\n"
    bytes << xref << "\nendstream\nendobj\nstartxref\n#{offsets[5]}\n%%EOF\n"
  end

  it "returns a valid report for a valid PDF" do
    report = described_class.validate(pdf)

    expect(report).to be_a(LensCore::Report)
    expect(report.valid).to be(true)
    expect(report.diagnostics).to be_empty
    expect(report.producer.to_h).to eq("name" => "eikogram-pdf", "version" => Eikogram::Pdf::VERSION)
    expect(report.profile.id).to eq("PDF")
    validate_schema(report)
  end

  it "accepts IO without closing it" do
    io = StringIO.new(pdf)

    expect(described_class.validate(io).valid).to be(true)
    expect(io).not_to be_closed
  end

  it "reports a broken xref instead of recovering or raising" do
    report = described_class.validate(pdf.sub("\nxref\n", "\nxrof\n"))
    offset = pdf[/startxref\s+(\d+)/, 1].to_i

    expect(report.valid).to be(false)
    expect(report.diagnostics.first).to have_attributes(
      severity: "error", kind: "pdf.parse", message: /cannot locate xref/
    )
    expect(report.diagnostics.first.location&.to_h).to eq("type" => "binary", "byte_offset" => offset)
    expect(report.diagnostics.first.context).to eq("source_position" => offset)
    validate_schema(report)
  end

  it "reports an out-of-bounds startxref as a parse diagnostic" do
    broken = pdf.sub(/startxref\n\d+/, "startxref\n#{pdf.bytesize + 4096}")
    report = described_class.validate(broken)

    expect(report.valid).to be(false)
    expect(report.diagnostics.first).to have_attributes(
      severity: "error", kind: "pdf.parse", message: /cannot locate xref/
    )
    expect(report.diagnostics.first.location&.to_h).to eq(
      "type" => "binary", "byte_offset" => pdf.bytesize + 4096
    )
    validate_schema(report)
  end

  it "reports a cyclic /Prev chain at the repeated xref offset" do
    offset = pdf[/startxref\s+(\d+)/, 1].to_i
    broken = pdf.sub(%r{/Size \d+}) { |entry| "#{entry} /Prev #{offset}" }
    report = Timeout.timeout(2) { described_class.validate(broken) }

    expect(report).to be_a(LensCore::Report)
    expect(report.valid).to be(false)
    expect(report.diagnostics.first).to have_attributes(
      severity: "error", kind: "pdf.parse", message: /cyclic.*Prev/
    )
    expect(report.diagnostics.first.location.byte_offset).to eq(offset)
    validate_schema(report)
  end

  {
    "Prev" => ["/X", "(x)", "1.5"],
    "Size" => ["5 0 R", "/Five", "[5]", "5.0", "-1", "8.5"],
  }.each do |key, values|
    values.each do |value|
      it "reports /#{key} #{value} as an invalid trailer entry" do
        broken = pdf.sub(%r{/Size \d+}) do |entry|
          key == "Prev" ? "#{entry} /Prev #{value}" : "/Size #{value}"
        end
        report = described_class.validate(broken)

        expect(report).to be_a(LensCore::Report)
        expect(report.valid).to be(false)
        expect(report.diagnostics.first).to have_attributes(
          severity: "error", kind: "pdf.parse", message: %r{/#{key}.*integer}
        )
        validate_schema(report)
      end
    end
  end

  {
    "truncated startxref" => ->(bytes) { bytes[0..-10] },
    "CRLF conversion" => ->(bytes) { bytes.gsub("\n", "\r\n") },
  }.each do |description, corrupt|
    it "locates the failed xref lookup after #{description}" do
      broken = corrupt.call(pdf)
      offset = broken[/startxref\s+(\d+)/, 1].to_i
      report = described_class.validate(broken)

      expect(report.valid).to be(false)
      expect(report.diagnostics.first).to have_attributes(
        severity: "error", kind: "pdf.parse", message: "cannot locate xref at #{offset}"
      )
      expect(report.diagnostics.first.location&.to_h).to eq("type" => "binary", "byte_offset" => offset)
      expect(report.diagnostics.first.context).to eq("source_position" => offset)
      validate_schema(report)
    end
  end

  it "reports a malformed xref entry at its file offset" do
    broken = pdf.sub(/\d{10} 00000 n/, "abcdefghij 00000 n")
    report = described_class.validate(broken)

    expect(report.valid).to be(false)
    expect(report.diagnostics.first).to have_attributes(
      severity: "error", kind: "pdf.parse", message: /malformed xref entry/
    )
    expect(report.diagnostics.first.location.byte_offset).to eq(broken.index("abcdefghij"))
    validate_schema(report)
  end

  {
    "all in-use offsets point at the PDF header" => ->(bytes) { bytes.gsub(/\d{10} 00000 n/, "0000000001 00000 n") },
    "an in-use offset points past EOF" => ->(bytes) { bytes.sub(/\d{10} 00000 n/, "0000099999 00000 n") },
    "an in-use offset lands before the object header" => lambda do |bytes|
      bytes.sub(/(\d{10}) 00000 n/) { format("%010d 00000 n", Regexp.last_match(1).to_i - 1) }
    end,
  }.each do |description, corrupt|
    it "reports a bad xref entry when #{description}" do
      broken = corrupt.call(pdf)
      report = described_class.validate(broken)
      bad_rows = []
      pdf.scan(/\d{10} 00000 n/) do |entry|
        offset = Regexp.last_match.begin(0)
        bad_rows << offset if broken.byteslice(offset, entry.bytesize) != entry
      end

      expect(report.valid).to be(false)
      expect(report.diagnostics.first).to have_attributes(
        kind: "pdf.parse", severity: "error", message: /xref offset.*object/
      )
      expect(bad_rows).to include(report.diagnostics.first.location.byte_offset)
      validate_schema(report)
      expect(Eikogram::Pdf.parse(broken).pages.count).to eq(1)
    end
  end

  it "locates a malformed trailer relative to the start of the file" do
    broken = pdf.sub("\ntrailer\n<<", "\ntrailer\n[ ")
    report = described_class.validate(broken)

    expect(report.valid).to be(false)
    expect(report.diagnostics.first.location.to_h).to eq(
      "type" => "binary", "byte_offset" => broken.index("[ ", broken.index("\ntrailer\n"))
    )
    validate_schema(report)
  end

  it "locates a malformed page relative to the start of the file" do
    broken = pdf.sub("/Type /Page\n", "/Type [Page\n")
    report = described_class.validate(broken)

    expect(report.valid).to be(false)
    expect(report.diagnostics.first).to have_attributes(kind: "pdf.parse", severity: "error")
    expect(report.diagnostics.first.location.byte_offset).to eq(broken.index("Page\n", broken.index("[Page")))
    validate_schema(report)
  end

  it "locates a bad hex digit at the offending byte in the file" do
    broken = pdf.sub("/Type /Page\n", "/Type <zz>\n")
    report = described_class.validate(broken)
    offset = broken.index("zz")

    expect(report.valid).to be(false)
    expect(report.diagnostics.first).to have_attributes(
      kind: "pdf.parse", message: "bad hex digit \"z\" at #{offset}"
    )
    expect(report.diagnostics.first.location.byte_offset).to eq(offset)
    validate_schema(report)
  end

  it "locates an unterminated literal string at its opening parenthesis" do
    broken = pdf.sub("/Type /Catalog", "/Type (Catalog")
    offset = broken.index("(Catalog")
    report = described_class.validate(broken)

    expect(report.valid).to be(false)
    expect(report.diagnostics.first).to have_attributes(
      severity: "error", kind: "pdf.parse", message: "unterminated string at #{offset}"
    )
    expect(report.diagnostics.first.location.to_h).to eq("type" => "binary", "byte_offset" => offset)
    expect(report.diagnostics.first.context).to eq("source_position" => offset)
    validate_schema(report)
  end

  malformed_values = { ")" => /unexpected token/, "<zz>" => /bad hex digit/ }
  [false, true].each do |compress|
    context "with #{compress ? 'Flate-compressed' : 'unfiltered'} object streams" do
      it "accepts the valid object-stream fixture" do
        expect(described_class.validate(object_stream_pdf("null", compress: compress)).valid).to be(true)
      end

      malformed_values.each do |bad_value, message|
        it "locates #{bad_value.inspect} by object number instead of a file offset" do
          report = described_class.validate(object_stream_pdf(bad_value, compress: compress))
          diagnostic = report.diagnostics.first

          expect(report.valid).to be(false)
          expect(diagnostic).to have_attributes(kind: "pdf.parse", message: message)
          expect(diagnostic.location.to_h).to eq(
            "type" => "binary", "record_index" => 3, "record_type" => "object"
          )
          expect(diagnostic.context.fetch("source_position")).to include(
            "object" => 3, "object_stream" => 4, "body_offset" => a_kind_of(Integer)
          )
          validate_schema(report)
        end
      end
    end
  end

  it "accepts a /MediaBox inherited through an intermediate /Pages node" do
    page = document.pages.first
    root = document.pages.pages_root
    root.value[:MediaBox] = page.value.delete(:MediaBox)
    child = document.add({ Type: :Pages, Parent: root.ref, Kids: [page.ref], Count: 1 })
    root.value[:Kids] = [child.ref]
    page.value[:Parent] = child.ref

    report = described_class.validate(pdf)

    expect(report.valid).to be(true)
    expect(report.diagnostics).to be_empty
  end

  it "reports a missing /MediaBox when /Parent points back to the page" do
    page = document.pages.first
    page.value.delete(:MediaBox)
    page.value[:Parent] = page.ref

    report = Timeout.timeout(2) { described_class.validate(pdf) }

    expect(report.valid).to be(false)
    expect(report.diagnostics.map(&:message)).to include("Page #{page.oid} has no /MediaBox")
  end

  it "maps each structural error and its object number" do
    page_oid = document.pages.first.oid
    document.add({ Missing: Eikogram::Pdf::Model::Reference.new(999, 0) })
    report = described_class.validate(pdf.gsub("/MediaBox", "/OtherBox"))

    expect(report.valid).to be(false)
    expect(report.diagnostics.map(&:message)).to contain_exactly(
      "Page #{page_oid} has no /MediaBox", /references 999 0 R \(unresolved\)/
    )
    expect(report.diagnostics.first.location.to_h).to eq(
      "type" => "binary", "record_index" => page_oid, "record_type" => "object"
    )
    expect(report.diagnostics.map(&:kind)).to eq(%w[pdf.validation pdf.validation])
    validate_schema(report)
  end

  malformed_dictionary_keys = %w[Root Pages]
  [nil, :a2b].each do |profile_name|
    malformed_dictionary_keys.each do |key|
      it "reports a numeric /#{key} value with #{profile_name || 'no'} conformance profile" do
        # Preserve object and xref offsets so validation reaches the bad value.
        broken = pdf.sub(%r{/#{key} \d+ 0 R}) { |entry| "/#{key} 5".ljust(entry.bytesize) }
        expect(broken).not_to eq(pdf)
        profile = Eikogram::Pdf::Conformance::PdfA.profiles.fetch(profile_name) if profile_name
        report = described_class.validate(broken, profile: profile)

        expect(report).to be_a(LensCore::Report)
        expect(report.valid).to be(false)
        expect(report.diagnostics.first).to have_attributes(
          severity: "error", kind: "pdf.validation", message: %r{/#{key}.*dictionary}
        )
        validate_schema(report)
      end
    end
  end

  [nil, :a2b].product([false, true]).each do |profile_name, nested|
    it "reports a #{nested ? 'child-to-parent' : 'self-referential'} /Kids cycle with #{profile_name || 'no'} profile" do
      page = document.pages.first
      root = document.pages.pages_root
      child = document.add({ Type: :Pages, Parent: root.ref, Kids: [page.ref], Count: 1 })
      root.value[:Kids] = [child.ref]
      page.value[:Parent] = child.ref
      # Replace a single reference without shifting any object offsets.
      original_kid = nested ? page : child
      broken = pdf.sub("/Kids [#{original_kid.oid} 0 R]", "/Kids [#{root.oid} 0 R]")
      profile = Eikogram::Pdf::Conformance::PdfA.profiles.fetch(profile_name) if profile_name
      report = described_class.validate(broken, profile: profile)

      expect(report).to be_a(LensCore::Report)
      expect(report.valid).to be(false)
      expect(report.diagnostics.first).to have_attributes(
        severity: "error", kind: "pdf.validation", message: %r{cyclic.*/Kids}
      )
      expect(report.diagnostics.first.location.to_h).to eq(
        "type" => "binary", "record_index" => root.oid, "record_type" => "object"
      )
      validate_schema(report)
    end
  end

  it "maps PDF/A rule IDs, clauses, severities and object labels" do
    report = described_class.validate(pdf, profile: Eikogram::Pdf::Conformance::PdfA.profiles.fetch(:a2b))
    metadata = report.diagnostics.find { |d| d.kind == "6.1-2" }
    language = report.diagnostics.find { |d| d.kind == "6.1-7" }

    expect(report.valid).to be(false)
    expect(report.profile.id).to eq("PDF/A-2")
    expect(metadata).to have_attributes(severity: "error", requirement_id: "ISO 19005-1 6.1")
    expect(metadata.location.to_h).to eq("type" => "binary", "record_type" => "Catalog")
    expect(language.severity).to eq("warning")
    validate_schema(report)
  end

  it "includes structural and conformance failures in the same report" do
    report = described_class.validate(
      pdf.gsub("/MediaBox", "/OtherBox"), profile: Eikogram::Pdf::Conformance::PdfA.profiles.fetch(:a2b)
    )

    expect(report.diagnostics.map(&:kind)).to include("pdf.validation", "6.1-2")
    validate_schema(report)
  end

  it "maps numeric conformance objects to binary record indices" do
    report = described_class.validate(pdf, profile: Eikogram::Pdf::Conformance::PdfX.profiles.fetch(:x4))
    trim_box = report.diagnostics.find { |d| d.kind == "px-2" }

    expect(trim_box.location.to_h).to eq(
      "type" => "binary", "record_index" => document.pages.first.oid, "record_type" => "object"
    )
    validate_schema(report)
  end

  it "keeps warning and info reports valid and uses rule IDs for unspecified clauses" do
    profile = Eikogram::Pdf::Conformance::RuleSet.new("advisory")
    %i[warning info].each do |severity|
      profile.register(Eikogram::Pdf::Conformance::Rule.new(
                         id: "advisory.#{severity}", severity: severity, check: ->(_doc) { "Advice" }
                       ))
    end
    report = described_class.validate(pdf, profile: profile)

    expect(report.valid).to be(true)
    expect(report.summary).to eq("errors" => 0, "warnings" => 1, "infos" => 1)
    expect(report.diagnostics.map(&:requirement_id)).to eq(%w[advisory.warning advisory.info])
    expect(report.diagnostics.map(&:location)).to eq([nil, nil])
    validate_schema(report)
  end

  it "preserves line/column source positions without claiming they are byte offsets" do
    error = Eikogram::Pdf::ParseError.new("bad token", source_position: [2, 3])
    allow(Eikogram::Pdf).to receive(:parse).and_raise(error)
    report = described_class.validate(pdf)

    expect(report.diagnostics.first.context).to eq("source_position" => [2, 3])
    expect(report.diagnostics.first.location).to be_nil
    validate_schema(report)
  end

  it "does not retain diagnostics between runs" do
    lens = described_class.new
    lens.validate(pdf.sub("\nxref\n", "\nxrof\n"))

    expect(lens.validate(pdf).diagnostics).to be_empty
  end

  it "does not hide unrelated programming errors" do
    allow(Eikogram::Pdf).to receive(:parse).and_raise(ArgumentError, "invalid argument")

    expect { described_class.validate(pdf) }.to raise_error(ArgumentError, "invalid argument")
  end

  it "loads lazily and explains how to install the missing optional dependency" do
    script = <<~RUBY
      require "eikogram/pdf"
      Eikogram::Pdf::Lens
      abort "lens_core loaded eagerly" if defined?(LensCore)
      module MissingLensCore
        def require(path)
          if path == "lens_core"
            error = LoadError.new("missing")
            error.define_singleton_method(:path) { "lens_core" }
            raise error
          end
          super
        end
      end
      Kernel.prepend(MissingLensCore)
      begin
        Eikogram::Pdf::Lens.new
        abort "missing dependency accepted"
      rescue LoadError => error
        puts error.message
      end
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, "-Ilib", "-e", script)

    expect(status).to be_success
    expect(output).to include("Eikogram::Pdf::Lens requires the optional lens_core gem", "claricle/lens_core")
  end
end
