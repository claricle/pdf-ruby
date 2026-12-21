# frozen_string_literal: true

require "zlib"

# Valid, small PDFs for repeatable object/filter/content round trips.
# This generator does not mutate arbitrary PDF bytes.
class PdfResourceInputs
  def self.seed
    Integer(ENV.fetch("EIKOGRAM_PDF_RESOURCE_SEED", "139"), 10)
  end

  def initialize(seed)
    @random = Random.new(seed)
  end

  def next_case
    operands = Array.new(4) { @random.rand(1..1000) }
    content = "q\n#{operands.join(' ')} re\nf\nQ\n"
    values = [@random.rand(-1000..1000), { Nested: [true, false, nil] }]
    document = Eikogram::Pdf::Document.new
    document.pages.add
    stream = document.add({ Filter: :FlateDecode, Values: values }, type: Eikogram::Pdf::Model::Cos::Stream)
    stream.stream = Zlib::Deflate.deflate(content)
    output = StringIO.new("".b)
    document.write(io: output)
    { bytes: output.string, oid: stream.oid, content: content, operands: operands, values: values }
  end
end
