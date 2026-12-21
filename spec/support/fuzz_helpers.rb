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
