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
    Integer(ENV.fetch("PDFRB_FUZZ_SEED", DEFAULT_SEED.to_s), 10)
  end

  def pdf_bytes(page_count)
    document = Pdfrb::Document.new
    page_count.times { document.pages.add }
    document.add({ Values: [nil, true, false, 42, 1.25, :Name, "text", { Nested: [] }] })
    stream = document.add({}, type: Pdfrb::Model::Cos::Stream)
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

  CONTENT_MUTATIONS = %i[
    truncated_operands unbalanced_q unbalanced_bt broken_inline_image
    huge_numbers deep_arrays deep_dicts
  ].freeze

  CONTENT_SEED_STREAMS = [
    "q\n1 0 0 1 10 20 cm\n0 0 10 10 re\nf\nQ\n",
    "BT\n/F1 12 Tf\n72 700 Td\n(Hello) Tj\n[(A) -120 (B)] TJ\nET\n",
    "q\nBI /W 2 /H 2 /BPC 8 /CS /G ID \x00\x01\x02\x03\nEI\nQ\n",
    "/P << /MCID 0 >> BDC\n0 0 m 5 5 l 10 0 l h S\nEMC\n",
  ].map { |s| s.b.freeze }.freeze

  def content_stream_bytes(random)
    CONTENT_SEED_STREAMS.sample(random: random)
  end

  def mutate_content(source, mutation, random)
    bytes = source.dup
    case mutation
    when :truncated_operands
      # Cut mid-stream so operands are left without their operator.
      bytes = bytes.byteslice(0, random.rand(1..bytes.bytesize))
    when :unbalanced_q
      bytes = (random.rand(2) == 0 ? "Q\n" * random.rand(1..50) : "q\n" * random.rand(1..2000)) + bytes
    when :unbalanced_bt
      bytes = (random.rand(2) == 0 ? "ET\n" * random.rand(1..50) : "BT\n" * random.rand(1..2000)) + bytes
    when :broken_inline_image
      broken = ["BI /W 2 /H", "BI /W 2 /H 2 ID abc", "BI ID EI", "BI /W ID \x00\xFF EI", "BI /F [/AHx /Fl] ID zz"].sample(random: random)
      bytes = bytes + broken.b
    when :huge_numbers
      digits = "9" * random.rand(20..4000)
      bytes = "#{digits} #{digits}.#{digits} -#{digits} 1e999 #{digits} #{digits} cm\n#{digits} 0 Td\n".b + bytes
    when :deep_arrays
      depth = random.rand(50..5000)
      bytes = ("[" * depth).b + bytes
      bytes = ("[" * depth + "]" * depth + " TJ\n").b + bytes if random.rand(2) == 0
    when :deep_dicts
      depth = random.rand(50..5000)
      bytes = ("<< /K " * depth).b + bytes
      bytes = ("<< /K " * depth + "1" + " >>" * depth + " BDC\n").b + bytes if random.rand(2) == 0
    else
      raise ArgumentError, "unknown content mutation: #{mutation}"
    end
    bytes
  end

  def process_content(bytes)
    Pdfrb::Content::Processor.new.process(bytes)
  rescue Pdfrb::Error => e
    e
  end

  def read_objects(bytes)
    document = Pdfrb.parse(bytes)
    # Parsing alone leaves the indirect object bodies unread.
    document.each_indirect_object { |_object| nil }
    document
  rescue Pdfrb::Error => e
    e
  end

  def heap_bytes
    GC.start
    ObjectSpace.memsize_of_all
  end
end
