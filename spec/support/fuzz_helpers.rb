# frozen_string_literal: true

require "objspace"
require "timeout"

module FuzzHelpers
  DEFAULT_SEED = 1018
  ITERATIONS = 64
  CASE_TIMEOUT = 2
  MAX_HEAP_GROWTH = 8 * 1024 * 1024
  MUTATIONS = %i[flip truncate splice duplicate_xref].freeze

  module_function

  def seed
    Integer(ENV.fetch("EIKOGRAM_PDF_FUZZ_SEED", DEFAULT_SEED.to_s), 10)
  end

  def pdf_bytes(page_count)
    document = Eikogram::Pdf::Document.new
    page_count.times { document.pages.add }
    document.add({ Values: [nil, true, false, 42, 1.25, :Name, "text", { Nested: [] }] })
    stream = document.add({}, type: Eikogram::Pdf::Model::Cos::Stream)
    stream.stream = "q\n0 0 10 10 re\nf\nQ\n".b
    output = StringIO.new("".b)
    document.write(io: output)
    output.string.freeze
  end

  def mutate(source, mutation, random)
    bytes = source.dup
    case mutation
    when :flip
      offset = random.rand(bytes.bytesize)
      bytes.setbyte(offset, bytes.getbyte(offset) ^ (1 << random.rand(8)))
    when :truncate
      bytes = bytes.byteslice(0, random.rand(bytes.bytesize))
    when :splice
      offset = random.rand(bytes.bytesize)
      length = random.rand(1..[32, bytes.bytesize - offset].min)
      bytes[offset, length] = random.bytes(random.rand(1..32))
    when :duplicate_xref
      offset = bytes.index("\nxref\n") + 1
      table = bytes.byteslice(offset...bytes.index("trailer", offset))
      bytes.insert(random.rand(bytes.bytesize + 1), table)
    else
      raise ArgumentError, "unknown mutation: #{mutation}"
    end
    bytes
  end

  CONTENT_MUTATIONS = %i[truncated_operands unbalanced_q unbalanced_bt broken_inline_image huge_numbers deep_arrays deep_dicts].freeze

  CONTENT_SEED_STREAMS = [
    "q\n1 0 0 1 10 20 cm\n0 0 10 10 re\nf\nQ\n",
    "BT\n/F1 12 Tf\n72 700 Td\n(Hello) Tj\n[(A) -120 (B)] TJ\nET\n",
    "q\nBI /W 2 /H 2 /BPC 8 /CS /G ID \x00\x01\x02\x03\nEI\nQ\n",
    "/P << /MCID 0 >> BDC\n0 0 m 5 5 l 10 0 l h S\nEMC\n",
  ].map { |s| s.b.freeze }.freeze

  def content_stream_bytes(random)
    CONTENT_SEED_STREAMS.sample(random: random)
  end

  BROKEN_INLINE_IMAGES = ["BI /W 2 /H", "BI /W 2 /H 2 ID abc", "BI ID EI", "BI /W ID \x00\xFF EI", "BI /F [/AHx /Fl] ID zz"].map { |s| s.b.freeze }.freeze

  # Depths straddle the default parser.max_nesting_depth of 100, so some
  # cases reach the processor and others hit the nesting limit.
  def mutate_content(source, mutation, random)
    case mutation
    when :truncated_operands
      # Cut mid-stream so operands are left without their operator.
      source.byteslice(0, random.rand(1..source.bytesize))
    when :unbalanced_q
      unbalanced("q", "Q", random) + source
    when :unbalanced_bt
      unbalanced("BT", "ET", random) + source
    when :broken_inline_image
      source + BROKEN_INLINE_IMAGES.sample(random: random)
    when :huge_numbers
      d = "9" * random.rand(20..4000)
      "#{d} #{d}.#{d} -#{d} 1e999 #{d} #{d} cm\n#{d} 0 Td\n".b + source
    when :deep_arrays
      depth = random.rand(50..5000)
      nested = random.rand(2).zero? ? "#{'[' * depth}#{']' * depth} TJ\n" : "[" * depth
      nested.b + source
    when :deep_dicts
      depth = random.rand(50..5000)
      nested = random.rand(2).zero? ? "/K #{'<< /K ' * depth}1#{' >>' * depth} BDC\n" : "<< /K " * depth
      nested.b + source
    else
      raise ArgumentError, "unknown content mutation: #{mutation}"
    end
  end

  # Many opening operators, or a few closing ones with nothing to close.
  def unbalanced(open, close, random)
    text = random.rand(2).zero? ? "#{open}\n" * random.rand(1..2000) : "#{close}\n" * random.rand(1..50)
    text.b
  end

  def process_content(bytes)
    Eikogram::Pdf::Content::Processor.new.process(bytes)
  rescue Eikogram::Pdf::Error => e
    e
  end

  def read_objects(bytes)
    document = Eikogram::Pdf.parse(bytes)
    # Parsing alone leaves the indirect object bodies unread.
    document.each_indirect_object { |_object| nil }
    document
  rescue Eikogram::Pdf::Error => e
    e
  end

  def heap_bytes
    GC.start
    ObjectSpace.memsize_of_all
  end
end
