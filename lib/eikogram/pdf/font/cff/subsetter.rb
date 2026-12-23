# frozen_string_literal: true

module Eikogram
  module Pdf
    module Font
      module CFF
        # Safe CFF subsetter (TN5176). Given the used glyph IDs,
        # produces a smaller CFF with:
        #
        #   * a CharStrings INDEX holding only .notdef + the used
        #     glyphs (original order, .notdef forced to gid 0);
        #   * a format-0 charset remapping SIDs to the new gids —
        #     unless the source charset was range-encoded or implicit,
        #     in which case the original charset bytes are copied
        #     verbatim (only safe when every glyph is kept);
        #   * the Global Subr INDEX, Private DICT, and Local Subr INDEX
        #     copied verbatim — subr references inside charstrings use
        #     biased absolute indices, which stay valid unchanged;
        #   * Name/String INDEXes and all other Top DICT data copied;
        #     the CharStrings / charset / Private offsets are
        #     re-encoded.
        class Subsetter
          NOTDEF_GID = 0

          attr_reader :cff, :glyph_ids

          def initialize(cff, glyph_ids)
            @cff = cff
            @glyph_ids = ([NOTDEF_GID] + glyph_ids).sort.uniq
          end

          def subset
            @subset ||= build
          end

          def glyph_map
            @glyph_map ||= glyph_ids.each_with_index.to_h { |old, new| [old, new] }
          end

          private

          def build
            return cff.data if cff.charstrings.nil? || keep_everything?
            # An implicit (default) charset cannot be remapped for a
            # subset; keep the full font rather than corrupt the glyph
            # mapping.
            return cff.data unless cff.charset_format.is_a?(Integer)

            new_charstrings = Index.new(glyph_ids.map { |gid| cff.charstring(gid) })
            charset = build_charset
            new_gsubrs = cff.global_subrs || Index.new([])
            priv = cff.private_span ? cff.data.byteslice(*cff.private_span) : "".b
            local = cff.local_subrs ? cff.local_subrs.serialize : "".b

            # Assemble: header + Name + TopDICT(stub) + String + GSubr,
            # then the trailing data whose offsets the Top DICT
            # records. The Top DICT is serialized twice: once with
            # zeroed offsets to fix its (variable) encoded length, then
            # with the real offsets.
            prefix = cff.data.byteslice(0, cff.header_size) \
                     + cff.name_index.serialize
            string_part = cff.string_index.serialize + new_gsubrs.serialize

            # The rewritten Top DICT replaces the item inside a rebuilt
            # Top DICT INDEX.
            placeholder = Eikogram::Pdf::Font::CFF::Index.new([rewrite_top_dict]).serialize
            tail_base = prefix.length + placeholder.bytesize + string_part.bytesize

            charstrings_off = tail_base
            charset_off = charstrings_off + new_charstrings.serialize.bytesize
            private_off = charset_off + charset.bytesize

            top = Eikogram::Pdf::Font::CFF::Index.new(
              [rewrite_top_dict(charstrings_off,
                                charset.empty? ? 0 : charset_off,
                                private_off)]
            ).serialize
            unless top.bytesize == placeholder.bytesize
              raise Eikogram::Pdf::Error, "CFF Top DICT size changed while patching offsets"
            end

            prefix + top + string_part + new_charstrings.serialize + charset + priv + local
          end

          def keep_everything?
            glyph_ids == (0...cff.num_glyphs).to_a
          end

          # Re-emit the charset as format 0 over the kept SIDs (formats
          # 0/1/2 all decode to SIDs; the subset uses the simple form).
          def build_charset
            return "".b if cff.charset_sids.empty?

            buf = +"".b
            buf << 0.chr
            glyph_ids.each do |gid|
              next if gid == NOTDEF_GID

              buf << [cff.sid_for_gid(gid) || 0].pack("n")
            end
            buf
          end

          # Re-encode the Top DICT with new offsets for operators 15
          # (charset), 17 (CharStrings) and 18 (Private [size offset]),
          # preserving every other entry byte-for-byte.
          # Offset operands are always encoded in the fixed 5-byte
          # form ([29, value]) so the Top DICT length is identical in
          # the sizing pass and the final pass.
          def rewrite_top_dict(charstrings_off = 0, charset_off = 0, private_off = 0)
            priv_size = cff.private_span ? cff.private_span[1] : 0
            raw = cff.top_dict.raw
            buf = +"".b
            cff.top_dict.entries.each do |entry|
              case entry.operator
              when 15 then buf << encode_offset(charset_off) << 15.chr
              when 17 then buf << encode_offset(charstrings_off) << 17.chr
              when 18 then buf << encode_offset(priv_size) << encode_offset(private_off) << 18.chr
              else buf << raw.byteslice(entry.start, entry.finish - entry.start)
              end
            end
            buf
          end

          def encode_offset(value)
            [29, value].pack("CN")
          end

          class << self
            # Subset the 'CFF ' table of an OTF (sfnt) byte string and
            # rebuild the container directory; other tables are copied
            # verbatim. Returns the new OTF bytes (or the original when
            # subsetting is not possible).
            def subset_otf(otf_bytes, glyph_ids)
              cff_table = Eikogram::Pdf::Font::Sfnt.table_bytes(otf_bytes, "CFF ")
              return otf_bytes unless cff_table

              subset = new(Eikogram::Pdf::Font::CFF::File.new(cff_table), glyph_ids).subset
              return otf_bytes if subset.bytesize >= cff_table.bytesize

              version, entries = Eikogram::Pdf::Font::Sfnt.parse_directory(otf_bytes)
              tables = entries.map do |entry|
                data = entry.tag == "CFF " ? subset : otf_bytes.byteslice(entry.offset, entry.byte_length)
                [entry.tag, data]
              end
              Eikogram::Pdf::Font::Sfnt.rebuild(version, tables)
            end
          end

          # Integer operand encoding (TN5176 Table 3).
          def encode_int(value)
            case value
            when -107..107 then (value + 139).chr
            when 108..1131 then [(247 + ((value - 108) / 256)).chr, ((value - 108) % 256).chr].join
            when -1131..-108 then [(251 - ((value + 108) / 256)).chr, (-(value + 108) % 256).chr].join
            when -32_767..32_767 then [28, value].pack("Cn")
            else [29, value].pack("CN")
            end
          end
        end
      end
    end
  end
end
