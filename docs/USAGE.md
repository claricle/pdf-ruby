# Eikogram::Pdf Usage Guide

A cookbook of common PDF tasks using eikogram-pdf.

## Creating a PDF

```ruby
require "eikogram/pdf"

doc = Eikogram::Pdf::Document.new
font = doc.fonts.add("Helvetica")
page = doc.pages.add
page.canvas.text("Hello, World!", at: [72, 720], font: font, size: 24)

doc.write("hello.pdf")
```

## Reading a PDF

```ruby
doc = Eikogram::Pdf.open("input.pdf")
puts "Pages: #{doc.pages.count}"
doc.pages.each do |page|
  text = Eikogram::Pdf::Task::ExtractText.call_single_page(page)
  puts text
end
```

## Drawing on a Canvas

```ruby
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

doc.write("drawing.pdf")
```

## Embedding an ICC Profile

```ruby
icc_bytes = File.binread("sRGB.icc")
cs = doc.colors.embed_icc_profile(icc_bytes)
page = doc.pages.first
cs_name = doc.colors.register(page, cs)
# Use cs_name in content stream: "/CS1 cs 0.5 0.3 0.2 scn"
```

## Tagged PDF (Accessibility)

```ruby
doc.structure.enable!
doc.catalog.value[:Lang] = "en-US"

doc_elem = doc.structure.add_element(:Document)
doc.structure.add_child(doc_elem, :H1, title: "Introduction")
doc.structure.add_child(doc_elem, :P)
```

## Optional Content Groups (Layers)

```ruby
doc.layers.add("Background Art", default_on: false)
doc.layers.add("Annotations")
doc.layers.sync!
```

## Interactive Forms (AcroForm)

```ruby
page = doc.pages.add
doc.form.add_text_field("username", page: page, rect: [50, 700, 250, 720])
doc.form.add_checkbox("agree", page: page, rect: [50, 650, 65, 665], checked: true)
doc.form.add_combo("country", page: page, rect: [50, 600, 200, 620],
                    options: ["US", "UK", "JP"], value: "US")
```

## Digital Signatures

```ruby
cert = OpenSSL::X509::Certificate.new(File.read("cert.pem"))
key = OpenSSL::PKey::RSA.new(File.read("key.pem"))

signed = Eikogram::Pdf::DigitalSignature::Signing.sign(doc, cert: cert, key: key,
                                                reason: "Approval")
File.binwrite("signed.pdf", signed)

# Verify
results = Eikogram::Pdf::DigitalSignature::Verification.verify(signed, trusted_certs: [cert])
puts "Valid: #{results.first.valid?}"
```

## Semantic Comparison (Diff)

```ruby
left = File.binread("v1.pdf")
right = File.binread("v2.pdf")
report = Eikogram::Pdf::Compare.compare(left, right)

puts "Pages: #{report.page_count_delta}"
puts "Fonts added: #{report.font_diff[:added]}"
puts "Equivalent: #{report.equivalent?}"
```

## PDF/A Generation

```ruby
doc = Eikogram::Pdf::Document.new
doc.enable_pdf_a!(part: 2, conformance: "B") # sRGB OutputIntent + pdfaid XMP
font = doc.fonts.add("/path/to/font.ttf")    # PDF/A requires embedded fonts
doc.pages.add.canvas.text("Archived", at: [72, 720], font: font, size: 24)
doc.write("archival.pdf")

# Validate with veraPDF (brew install verapdf):
result = Eikogram::Pdf::Task::VeraPdfCrossCheck.call("archival.pdf", flavour: :a2b)
puts result.compliant? ? "PASS" : result.failures.map(&:message)
```

## Conformance Validation

```ruby
doc = Eikogram::Pdf.open("archival.pdf")

# PDF/A
result = Eikogram::Pdf::Conformance::PdfA.validate(doc, level: :a2b)
puts "PDF/A-2b: #{result.passed? ? 'PASS' : 'FAIL'}"
result.errors.each { |e| puts "  ERROR: #{e.message}" }

# PDF/UA
result = Eikogram::Pdf::Conformance::PdfUA.validate(doc)
puts "PDF/UA: #{result.passed? ? 'PASS' : 'FAIL'}"
```

## Linearization (Fast Web View)

```ruby
doc = Eikogram::Pdf.open("large.pdf")
io = StringIO.new
Eikogram::Pdf::Linearization::Writer.new(doc).write(io)
File.binwrite("linearized.pdf", io.string)
```

## Encryption

```ruby
doc = Eikogram::Pdf::Document.new
doc.pages.add
doc.metadata[:Title] = "Confidential"
doc.encrypt!(user_password: "secret", owner_password: "owner", bits: 128)
doc.write("encrypted.pdf")

# Opening an encrypted document — strings and streams decrypt on
# read; a wrong password raises Eikogram::Pdf::EncryptionError:
doc = Eikogram::Pdf.open("encrypted.pdf",
                 config: { "encryption.password" => "secret" })
doc.metadata[:Title] # => "Confidential"

# Removing encryption from a parsed document:
doc.decrypt!
doc.write("decrypted.pdf")
```

## Bookmarks (Outlines)

```ruby
doc = Eikogram::Pdf::Document.new
page = doc.pages.add
font = doc.fonts.add("Helvetica")
page.canvas.text("Intro", at: [72, 720], font: font, size: 12)

chapter = doc.outline.add("Chapter 1", dest: :xyz)
chapter.add_child(Eikogram::Pdf::Document::OutlineEntry.new(title: "1.1", dest: :xyz))
doc.outline.add("Chapter 2", dest: :xyz)
doc.outline.build!
doc.write("bookmarked.pdf")

# Reading an outline back (depth-first, parents before children):
doc = Eikogram::Pdf.open("bookmarked.pdf")
doc.outline.each do |item|
  puts item.title   # "Chapter 1", "1.1", "Chapter 2"
end
```

## Merging PDFs

```ruby
target = Eikogram::Pdf.open("base.pdf")
source = Eikogram::Pdf.open("appendix.pdf")
Eikogram::Pdf::Task::Merge.call(target, source)
target.write("merged.pdf")
```

## Extracting Images

```ruby
doc = Eikogram::Pdf.open("input.pdf")
images = Eikogram::Pdf::Task::ExtractImages.call(doc)
images.each_with_index do |img, i|
  File.binwrite("image_#{i}.#{img[:format]}", img[:data])
end
```

## Listing Fonts (Embedded vs Referenced)

```ruby
doc = Eikogram::Pdf.open("input.pdf")
Eikogram::Pdf::Task::FontInventory.call(doc).each do |font|
  status = font.embedded ? "embedded (#{font.font_program})" : "referenced"
  puts "#{font.base_font} #{font.subtype} #{status} pages=#{font.page_indices.inspect}"
end
# Helvetica Type1 referenced pages=[0]
```

`embedded` is true when the font file is stored in the PDF, and
`font_program` names its format (for example `:truetype`); it is `nil` for
fonts that are only referenced. `page_indices` are zero-based.

## Listing Colour Spaces and XObjects

```ruby
doc = Eikogram::Pdf.open("input.pdf")
Eikogram::Pdf::Task::ColorSpaceInventory.call(doc).each do |cs|
  puts "#{cs.name} #{cs.family} components=#{cs.components} pages=#{cs.page_indices.inspect}"
end
# CS0 DeviceRGB components=3 pages=[0]

Eikogram::Pdf::Task::XObjectInventory.call(doc).each do |x|
  puts "#{x.kind} #{x.width}x#{x.height} pages=#{x.page_indices.inspect}"
end
# Image 4x2 pages=[0]
```

Both walk page resources, including nested Forms, and list each distinct
colour space or XObject once. ICC, Separation and DeviceN spaces also fill
`icc_n`, `alternate` and `colorant_names`; Indexed and Pattern spaces report
their `base`. Forms report `bbox` and their transparency `group`.
`page_indices` are zero-based.

## Walking Content with a Processor (gs, sh, Do)

`Content::Processor` walks a content stream, keeps the graphics state, and
calls hooks you override. Give it the page's `resources:` and the `document:`
so `gs` (ExtGState), `sh` (shading) and `Do` (XObject) can be resolved.

```ruby
class Counter < Eikogram::Pdf::Content::Processor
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

doc = Eikogram::Pdf::Document.new
form = doc.add({ Type: :XObject, Subtype: :Form, BBox: [0, 0, 10, 10],
                 Group: { S: :Transparency, I: true } },
               type: Eikogram::Pdf::Model::Cos::Stream)
form.stream = "0 0 10 10 re f"
resources = { ExtGState: { Half: { ca: 0.5 } }, XObject: { Fm1: form.ref } }

counter = Counter.new(resources: resources, document: doc)
counter.process("/Half gs 0 0 5 5 re f /Fm1 Do")
counter.alphas  # => [0.5, 0.5]  (page path, then the path inside the form)
counter.forms   # => 1
counter.groups  # => 1
```

`gs` merges the named ExtGState into `graphics_state` (`fill_alpha`,
`stroke_alpha`, `blend_mode`, `soft_mask`, `line_width`, ...). `sh` resolves
the shading and calls `draw_shading(shading, graphics_state)` with a typed
`ShadingType1`–`ShadingType7`. `Do` calls `draw_image(image, graphics_state)`
for an Image, and draws a Form in place: its `/Matrix` and `/BBox` apply, its
`/Resources` take effect, and a `/Group /S /Transparency` form is bracketed by
`begin_transparency_group(group, graphics_state)` and
`end_transparency_group(group)`, where `group` has `isolated`, `knockout` and
`color_space`. A name missing from the resources, or a resource that cannot be
read, adds an `ExtGStateUnavailable`, `ShadingUnavailable` or
`XObjectUnavailable` entry (`name`, `page`, `reason`) to `warnings` instead
of raising. A form that invokes itself, or nests deeper than
`content.max_form_depth`, raises `FormRecursionError`.

## Ractors (parallel work)

Class-level state is split two ways: global read-only content (the Adobe
Glyph List, the configuration defaults, the published registries) is built
once, deep-frozen and shared with every Ractor, while anything mutable — the
logger, the text shaper, registry tables, per-run caches — lives in
`Eikogram::Pdf.context`, which is per Ractor.

```ruby
# Configuration set on the main Ractor does not leak into a worker:
Eikogram::Pdf.logger = Logger.new($stdout)

worker = Ractor.new(bytes) do |src|
  document = Eikogram::Pdf.parse(src)
  document.pages.size
end
worker.value # => 1
```

A `Ractor.new` block cannot capture the enclosing scope, so name classes in
full inside it. Load the gem in the main Ractor before spawning workers:
Ruby 3.4+ can autoload inside a worker Ractor, earlier rubies raise
`Ractor::UnsafeError`. On Ruby 3.x the result accessor is `worker.take`;
`Ractor#value` replaced it in Ruby 4.0.

## CLI

```sh
eikogram-pdf info input.pdf
eikogram-pdf extract-text input.pdf
eikogram-pdf fonts input.pdf
eikogram-pdf resources input.pdf
eikogram-pdf merge a.pdf b.pdf -o merged.pdf
eikogram-pdf diff v1.pdf v2.pdf
eikogram-pdf encrypt input.pdf -o encrypted.pdf
eikogram-pdf optimize input.pdf -o optimized.pdf
```
