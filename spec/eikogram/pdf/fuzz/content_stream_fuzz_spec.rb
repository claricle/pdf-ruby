# frozen_string_literal: true

require "spec_helper"
require_relative "../../../support/fuzz_helpers"

RSpec.describe "seeded content-stream fuzzing" do
  before do
    # Warm lazy classes before measuring the heap of individual cases.
    FuzzHelpers::CONTENT_SEED_STREAMS.each { |bytes| FuzzHelpers.process_content(bytes) }
  end

  FuzzHelpers::ITERATIONS.times do |iteration|
    mutation = FuzzHelpers::CONTENT_MUTATIONS[iteration % FuzzHelpers::CONTENT_MUTATIONS.length]
    label = "EIKOGRAM_PDF_FUZZ_SEED=#{FuzzHelpers.seed} iteration=#{iteration} mutation=#{mutation}"

    it "returns the processor or a typed error within resource bounds (#{label})" do
      random = Random.new(FuzzHelpers.seed + iteration)
      mutation = FuzzHelpers::CONTENT_MUTATIONS[iteration % FuzzHelpers::CONTENT_MUTATIONS.length]
      bytes = FuzzHelpers.mutate_content(FuzzHelpers.content_stream_bytes(random), mutation, random)
      before_bytes = FuzzHelpers.heap_bytes
      outcome = Timeout.timeout(FuzzHelpers::CASE_TIMEOUT) { FuzzHelpers.process_content(bytes) }
      growth = FuzzHelpers.heap_bytes - before_bytes

      expect(outcome).to be_a(Eikogram::Pdf::Content::Processor).or be_a(Eikogram::Pdf::Error)
      expect(growth).to be <= FuzzHelpers::MAX_HEAP_GROWTH
    end
  end

  # Well-formed streams: parse, serialize, parse again must give the same
  # operator list. Operand shapes by operator name.
  def round_trip_shapes
    {
      "q" => [], "Q" => [], "BT" => [], "ET" => [], "h" => [], "f" => [], "S" => [], "EMC" => [],
      "cm" => %i[num] * 6, "re" => %i[num] * 4, "m" => %i[num] * 2, "l" => %i[num] * 2,
      "c" => %i[num] * 6, "w" => %i[num], "Td" => %i[num] * 2, "Tm" => %i[num] * 6,
      "rg" => %i[num] * 3, "g" => %i[num], "Tf" => %i[name num], "gs" => %i[name], "Do" => %i[name],
      "Tj" => %i[string], "TJ" => %i[array], "BMC" => %i[name]
    }
  end

  def random_operand(kind, random)
    case kind
    when :num then random.rand(2).zero? ? random.rand(-1000..1000) : random.rand(-2000..2000) / 2.0
    when :name then :"N#{random.rand(100)}"
    when :string then Array.new(random.rand(0..12)) { random.rand(32..126).chr }.join.b
    when :array then Array.new(random.rand(0..5)) { random.rand(2).zero? ? random_operand(:string, random) : random_operand(:num, random) }
    end
  end

  def random_well_formed_stream(random)
    serializer = Eikogram::Pdf::Serializer.new
    Array.new(random.rand(1..40)) do
      name, kinds = round_trip_shapes.to_a.sample(random: random)
      operands = kinds.map { |kind| random_operand(kind, random) }
      Eikogram::Pdf::Content::Operator[name].serialize(serializer, *operands)
    end.join
  end

  def random_inline_image(random)
    width = random.rand(1..16)
    height = random.rand(1..16)
    space, components = { G: 1, RGB: 3, CMYK: 4 }.to_a.sample(random: random)
    header = { Width: width, Height: height, BitsPerComponent: 8, ColorSpace: space }
    pixels = random.bytes(width * height * components)

    # The parser skips leading whitespace after ID and scans for whitespace + EI.
    # Encode ambiguous payloads so the generated stream has a single boundary.
    if random.rand(2).zero? || pixels.match?(/\A[\x00\t\n\f\r ]|[\x00\t\n\f\r ]EI/n)
      header[:Filter] = :AHx
      pixels = "#{pixels.unpack1('H*')}>".b
    end
    Eikogram::Pdf::Content::InlineImage.new(header: header, data: pixels)
  end

  def inline_image_invocations(image)
    serializer = Eikogram::Pdf::Serializer.new
    prefix = Eikogram::Pdf::Content::Operator["BI"].serialize(serializer, **image.header)
    stream = "q\n".b << prefix << image.data << "\nEI\nQ\n"
    Eikogram::Pdf::Content::Parser.parse(stream).each_invocation.to_a
  end

  FuzzHelpers::ITERATIONS.times do |iteration|
    label = "EIKOGRAM_PDF_FUZZ_SEED=#{FuzzHelpers.seed} iteration=#{iteration}"

    it "parse, serialize, parse gives the same operator list (#{label})" do
      random = Random.new(FuzzHelpers.seed + iteration)
      source = random_well_formed_stream(random)
      first = Eikogram::Pdf::Content::Parser.parse(source).each_invocation.to_a
      serializer = Eikogram::Pdf::Serializer.new
      text = first.map { |operator, operands| operator.serialize(serializer, *operands) }.join
      second = Eikogram::Pdf::Content::Parser.parse(text).each_invocation.to_a

      expect(second).to eq(first)
    end

    it "round-trips the inline image header and payload between q and Q (#{label})" do
      image = random_inline_image(Random.new(FuzzHelpers.seed + iteration))
      expected = [
        [Eikogram::Pdf::Content::Operator["q"], []],
        [Eikogram::Pdf::Content::Operator["BI"], [have_attributes(header: image.header, data: image.data)]],
        [Eikogram::Pdf::Content::Operator["Q"], []],
      ]
      first = inline_image_invocations(image)
      expect(first).to match(expected)
      second = inline_image_invocations(first[1].last.first)
      expect(second).to match(expected)
    end
  end
end
