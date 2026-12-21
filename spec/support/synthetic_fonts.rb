# frozen_string_literal: true

# Minimal sfnt programs for deterministic font embedding and read-back specs.
module SyntheticFonts
  def charstrings
    [
      "\x8b\x0e".b,                 # gid 0 (.notdef)
      "\xf7\x00\x8b\x0e".b,         # gid 1
      "\xf8\x56\x8b\x0e".b,         # gid 2
      "\xf8\x57\xf8\x58\x8b\x0e".b, # gid 3
    ]
  end

  def serialize_index(items)
    return [0].pack("n") if items.empty?

    offsets = [1]
    items.each { |i| offsets << (offsets.last + i.bytesize) }
    off_size = offsets.last < 0x100 ? 1 : 2
    buf = +"".b
    buf << [items.size].pack("n") << off_size.chr
    offsets.each { |o| buf << [o].pack(off_size == 1 ? "C" : "n") }
    items.each { |i| buf << i.b }
    buf
  end

  def private_size
    2 # Private DICT: subrs delta operand + operator
  end

  def build_top_dict(charset_off, cs_off, priv_off)
    buf = +"".b
    buf << [28, 391].pack("Cn") << 0.chr # version SID
    buf << [28, 392].pack("Cn") << 2.chr # FullName SID
    buf << [29, charset_off].pack("CN") << 15.chr
    buf << [29, cs_off].pack("CN") << 17.chr
    buf << [29, private_size].pack("CN") << [29, priv_off].pack("CN") << 18.chr
    buf
  end

  def cff_table
    header = [1, 0, 4, 4].pack("C4")
    name_index = serialize_index(["TestFont".b])
    string_index = serialize_index(["1.000".b])
    gsubr = serialize_index([])
    top_index = serialize_index([build_top_dict(0, 0, 0)])
    tail_base = header.bytesize + name_index.bytesize + top_index.bytesize +
      string_index.bytesize + gsubr.bytesize

    charset = (+"\x00".b) + [11, 12, 13].pack("n3")
    cs_index = serialize_index(charstrings)
    private_dict = +"\x8D\x13".b
    local_subrs = serialize_index(["\x8b\x0e".b, "\x8b\x0f".b])

    cs_off = tail_base
    charset_off = cs_off + cs_index.bytesize
    priv_off = charset_off + charset.bytesize
    top_index = serialize_index([build_top_dict(charset_off, cs_off, priv_off)])

    header + name_index + top_index + string_index + gsubr + cs_index +
      charset + private_dict + local_subrs
  end

  def cmap_table
    # Format 0 byte map mapping "H" (0x48) -> gid 1. Encoding record:
    # platform 3, encoding 1, u32 subtable offset.
    map = Array.new(256, 0)
    map[0x48] = 1
    [0, 1].pack("n2") + [3, 1].pack("n2") + [12].pack("N") +
      [0, 262, 0].pack("n3") + map.pack("C256")
  end

  def name_table
    str = "TestFont-Regular".encode(Encoding::UTF_16BE).b
    [0, 1, 6 + 12].pack("n3") +
      [3, 1, 0x409, 6, str.bytesize, 0].pack("n6") + str
  end

  def otf_bytes
    Eikogram::Pdf::Font::Sfnt.rebuild(
      "OTTO".b,
      [["CFF ", cff_table], ["cmap", cmap_table], ["name", name_table]]
    )
  end

  def ttf_bytes
    Eikogram::Pdf::Font::Sfnt.rebuild(
      "\x00\x01\x00\x00".b, [["name", name_table]]
    )
  end
end
