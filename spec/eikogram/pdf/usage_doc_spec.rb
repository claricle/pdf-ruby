# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require "stringio"

# Executes the code snippets documented in docs/USAGE.md so the
# cookbook cannot silently drift from the real API.
RSpec.describe "docs/USAGE.md cookbook" do
  let(:dir) { Dir.mktmpdir }
  let(:counter_class) do
    Class.new(Eikogram::Pdf::Content::Processor) do
      attr_reader :alphas, :forms, :groups, :images

      def initialize(**)
        super
        @alphas = []
        @forms = @groups = @images = 0
      end

      def paint_xobject(name)
        @forms += 1
        super
      end

      def draw_image(_image, _graphics_state)
        @images += 1
        @forms -= 1
      end

      def begin_transparency_group(_group, _graphics_state)
        @groups += 1
      end

      def paint_path(**)
        @alphas << graphics_state.fill_alpha
      end
    end
  end

  def tmp(name)
    File.join(dir, name)
  end

  it "creating a PDF" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add("Helvetica")
    page = doc.pages.add
    page.canvas.text("Hello, World!", at: [72, 720], font: font, size: 24)

    path = tmp("hello.pdf")
    doc.write(path)
    expect(File.binread(path)).to start_with("%PDF-")
    expect(Eikogram::Pdf.open(path).pages.count).to eq(1)
  end

  it "reading a PDF" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add("Helvetica")
    2.times { |i| doc.pages.add.canvas.text("Page #{i}", at: [72, 720], font: font, size: 12) }
    path = tmp("read.pdf")
    doc.write(path)

    doc = Eikogram::Pdf.open(path)
    expect(doc.pages.count).to eq(2)
    texts = doc.pages.map { |page| Eikogram::Pdf::Task::ExtractText.call_single_page(page) }
    expect(texts.first).to include("Page 0")
    expect(texts.last).to include("Page 1")
  end

  it "drawing on a canvas" do
    doc = Eikogram::Pdf::Document.new
    page = doc.pages.add
    font = doc.fonts.add("Helvetica")

    page.canvas.tap do |c|
      c.text("Title", at: [72, 720], font: font, size: 18)
      c.rectangle(point: [72, 700], width: 200, height: 50)
      c.stroke
      c.line(from: [72, 600], to: [300, 600])
      c.stroke
    end

    path = tmp("drawing.pdf")
    doc.write(path)
    reopened = Eikogram::Pdf.open(path)
    content = reopened.pages.first.value[:Contents]
    expect(content).not_to be_nil
  end

  it "tagged PDF (accessibility)" do
    doc = Eikogram::Pdf::Document.new
    doc.structure.enable!
    doc.catalog.value[:Lang] = "en-US"

    doc_elem = doc.structure.add_element(:Document)
    doc.structure.add_child(doc_elem, :H1, title: "Introduction")
    doc.structure.add_child(doc_elem, :P)

    path = tmp("tagged.pdf")
    doc.write(path)
    reopened = Eikogram::Pdf.open(path)
    expect(reopened.catalog.value[:StructTreeRoot]).not_to be_nil
    expect(reopened.catalog.value[:Lang]).to eq("en-US")
  end

  it "optional content groups (layers)" do
    doc = Eikogram::Pdf::Document.new
    doc.layers.add("Background Art", default_on: false)
    doc.layers.add("Annotations")
    doc.layers.sync!

    path = tmp("layers.pdf")
    doc.write(path)
    reopened = Eikogram::Pdf.open(path)
    oc_props = reopened.catalog.value[:OCProperties]
    expect(oc_props).not_to be_nil
  end

  it "interactive forms (AcroForm)" do
    doc = Eikogram::Pdf::Document.new
    page = doc.pages.add
    doc.form.add_text_field("username", page: page, rect: [50, 700, 250, 720])
    doc.form.add_checkbox("agree", page: page, rect: [50, 650, 65, 665], checked: true)
    doc.form.add_combo("country", page: page, rect: [50, 600, 200, 620],
                                  options: %w[US UK JP], value: "US")

    path = tmp("form.pdf")
    doc.write(path)
    reopened = Eikogram::Pdf.open(path)
    acro = reopened.catalog.value[:AcroForm]
    expect(acro).not_to be_nil
  end

  it "semantic comparison (diff)" do
    left_doc = Eikogram::Pdf::Document.new
    left_doc.pages.add
    left = tmp("v1.pdf")
    left_doc.write(left)

    right_doc = Eikogram::Pdf::Document.new
    2.times { right_doc.pages.add }
    right = tmp("v2.pdf")
    right_doc.write(right)

    report = Eikogram::Pdf::Compare.compare(File.binread(left), File.binread(right))
    expect(report.page_count_delta).to eq(1)
    expect(report.equivalent?).to be false
  end

  it "merging PDFs" do
    target = Eikogram::Pdf::Document.new
    target.pages.add
    target_path = tmp("base.pdf")
    target.write(target_path)

    source = Eikogram::Pdf::Document.new
    2.times { source.pages.add }
    source_path = tmp("appendix.pdf")
    source.write(source_path)

    merged = Eikogram::Pdf.open(target_path)
    Eikogram::Pdf::Task::Merge.call(merged, Eikogram::Pdf.open(source_path))
    out = tmp("merged.pdf")
    merged.write(out)
    expect(Eikogram::Pdf.open(out).pages.count).to eq(3)
  end

  it "extracting images" do
    fixture = fixtures_path("simple-graphics.pdf")
    skip "fixture corpus not pulled" unless File.exist?(fixture)

    images = Eikogram::Pdf::Task::ExtractImages.call(Eikogram::Pdf.open(fixture))
    expect(images).to be_an(Array)
  end

  it "listing fonts" do
    doc = Eikogram::Pdf::Document.new
    font = doc.fonts.add("Helvetica")
    doc.pages.add.canvas.text("Hi", at: [72, 720], font: font, size: 12)
    path = tmp("fonts.pdf")
    doc.write(path)

    doc = Eikogram::Pdf.open(path)
    lines = Eikogram::Pdf::Task::FontInventory.call(doc).map do |f|
      status = f.embedded ? "embedded (#{f.font_program})" : "referenced"
      "#{f.base_font} #{f.subtype} #{status} pages=#{f.page_indices.inspect}"
    end
    expect(lines).to eq(["Helvetica Type1 referenced pages=[0]"])
  end

  it "listing colour spaces and XObjects" do
    doc = Eikogram::Pdf::Document.new
    photo = doc.add({ Type: :XObject, Subtype: :Image, Width: 4, Height: 2,
                      ColorSpace: :DeviceRGB, BitsPerComponent: 8 },
                    type: Eikogram::Pdf::Model::Cos::Stream)
    photo.stream = "x" * 24
    doc.pages.add[:Resources] = { ColorSpace: { CS0: :DeviceRGB }, XObject: { Im1: photo.ref } }
    path = tmp("resources.pdf")
    doc.write(path)

    doc = Eikogram::Pdf.open(path)
    spaces = Eikogram::Pdf::Task::ColorSpaceInventory.call(doc).map do |cs|
      "#{cs.name} #{cs.family} components=#{cs.components} pages=#{cs.page_indices.inspect}"
    end
    xobjects = Eikogram::Pdf::Task::XObjectInventory.call(doc).map do |x|
      "#{x.kind} #{x.width}x#{x.height} pages=#{x.page_indices.inspect}"
    end
    expect(spaces).to eq(["CS0 DeviceRGB components=3 pages=[0]"])
    expect(xobjects).to eq(["Image 4x2 pages=[0]"])
  end

  it "walking content with a Processor (gs, sh, Do)" do
    doc = Eikogram::Pdf::Document.new
    form = doc.add({ Type: :XObject, Subtype: :Form, BBox: [0, 0, 10, 10],
                     Group: { S: :Transparency, I: true } },
                   type: Eikogram::Pdf::Model::Cos::Stream)
    form.stream = "0 0 10 10 re f"
    resources = { ExtGState: { Half: { ca: 0.5 } }, XObject: { Fm1: form.ref } }

    counter = counter_class.new(resources: resources, document: doc)
    counter.process("/Half gs 0 0 5 5 re f /Fm1 Do")
    expect(counter.alphas).to eq([0.5, 0.5])
    expect(counter.forms).to eq(1)
    expect(counter.groups).to eq(1)
    expect(counter.warnings).to be_empty
  end

  it "encryption" do
    doc = Eikogram::Pdf::Document.new
    doc.pages.add
    doc.metadata[:Title] = "Confidential"
    encrypted = tmp("encrypted.pdf")
    doc.encrypt!(user_password: "secret", owner_password: "owner", bits: 128)
    doc.write(encrypted)
    expect(File.binread(encrypted)).to include("/Encrypt")
    expect(File.binread(encrypted)).not_to include("Confidential")

    reopened = Eikogram::Pdf.open(encrypted,
                                  config: { "encryption.password" => "secret" })
    expect(reopened.pages.count).to eq(1)
    expect(reopened.metadata[:Title]).to eq("Confidential")

    wrong_pw = Eikogram::Pdf.open(encrypted,
                                  config: { "encryption.password" => "wrong" })
    expect { wrong_pw.metadata[:Title] }
      .to raise_error(Eikogram::Pdf::EncryptionError)
  end

  it "bookmarks (outlines)" do
    doc = Eikogram::Pdf::Document.new
    page = doc.pages.add
    font = doc.fonts.add("Helvetica")
    page.canvas.text("Intro", at: [72, 720], font: font, size: 12)

    chapter = doc.outline.add("Chapter 1", dest: :xyz)
    chapter.add_child(Eikogram::Pdf::Document::OutlineEntry.new(title: "1.1", dest: :xyz))
    doc.outline.add("Chapter 2", dest: :xyz)
    doc.outline.build!
    path = tmp("bookmarked.pdf")
    doc.write(path)

    reopened = Eikogram::Pdf.open(path)
    expect(reopened.outline.each.map(&:title))
      .to eq(["Chapter 1", "1.1", "Chapter 2"])
  end

  it "Eikogram::Pdf.parse accepts bytes and IO" do
    doc = Eikogram::Pdf::Document.new
    doc.pages.add
    path = tmp("parse.pdf")
    doc.write(path)
    bytes = File.binread(path)

    expect(Eikogram::Pdf.parse(bytes).pages.count).to eq(1)
    expect(Eikogram::Pdf.parse(StringIO.new(bytes)).pages.count).to eq(1)
  end

  it "PDF/A generation with veraPDF validation" do
    font_path = [
      "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
      "/System/Library/Fonts/Supplemental/Arial.ttf",
    ].find { |f| File.exist?(f) }
    skip "no system TTF available" unless font_path

    doc = Eikogram::Pdf::Document.new
    doc.enable_pdf_a!(part: 2, conformance: "B")
    font = doc.fonts.add(font_path)
    doc.pages.add.canvas.text("Archived", at: [72, 720], font: font, size: 24)
    path = tmp("archival.pdf")
    doc.write(path)

    check = Eikogram::Pdf::Task::VeraPdfCrossCheck
    skip "verapdf not installed" unless check.available?

    result = check.call(path, flavour: :a2b)
    expect(result.failures).to eq([])
    expect(result).to be_compliant
  end

  it "ractors (parallel work)" do
    Eikogram::Pdf.logger = Logger.new($stdout)
    document = Eikogram::Pdf::Document.new
    document.pages.add
    io = StringIO.new("".b)
    document.write(io: io)

    worker = worker_ractor(io.string) do |src|
      Eikogram::Pdf.parse(src).pages.size
    end

    expect(ractor_result(worker)).to eq(1)
  end

  def fixtures_path(name)
    File.expand_path("../../fixtures/pdf-core-examples/AnnexH-Examples/#{name}", __dir__)
  end
end
