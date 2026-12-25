# frozen_string_literal: true

module Eikogram
  module Pdf
    module Font
      # Adobe Glyph List — maps glyph names to Unicode codepoints.
      # Loaded from data/eikogram/pdf/glyphlist.txt.
      module GlyphList
        class << self
          # The Adobe Glyph List: { glyph name => Unicode string }.
          #
          # @return [Hash<String, String>] the frozen, shareable table
          def table
            TABLE
          end

          def [](glyph_name)
            TABLE[glyph_name]
          end

          def unicode_for(glyph_name)
            TABLE[glyph_name]
          end

          private

          def parse(text)
            text.each_line.with_object({}) do |line, h|
              next if line.start_with?("#")

              # Only the line ending is removed, and the value is everything
              # after the first semicolon, verbatim: the value is the glyph
              # itself, and for "space; ", "controlCR;\r" or "semicolon;;"
              # that is a whitespace or punctuation character.
              bare = line.delete_suffix("\n")
              semicolon = bare.index(";")
              next unless semicolon

              name = bare[0...semicolon]
              value = bare[(semicolon + 1)..]
              # A literal newline cannot sit inside a line, so the one glyph
              # whose value is the line terminator itself ("controlLF;")
              # ends its line at the semicolon.
              value = "\n" if value.empty? && line.end_with?("\n")
              # Glyphlist files come in two formats: Adobe's canonical
              # ("2013 2014" — four-hex-digit codepoints, space-separated)
              # and repackagings that use literal Unicode ("–", and the
              # single-letter glyph names "B;B"). Only the canonical fields
              # are codepoints: a one- or two-character value is a literal,
              # never 0x0B.
              h[name] = if value.match?(CODEPOINTS)
                          value.split.map { |hex| [hex.to_i(16)].pack("U") }.join
                        else
                          value
                        end
            end
          end
        end

        # GLOBAL READ-ONLY: Adobe's canonical codepoint fields -- four to six
        # hex digits each, space-separated -- frozen so every Ractor reads
        # the same pattern.
        CODEPOINTS = Ractor.make_shareable(/\A[0-9A-Fa-f]{4,6}(?: [0-9A-Fa-f]{4,6})*\z/)

        # GLOBAL READ-ONLY: parsed once when this file loads, deep-frozen and
        # shareable, so every Ractor reads the same table. Nothing ever
        # writes it — a later write is a bug.
        TABLE = begin
          path = File.join(Eikogram::Pdf::DataDir.root, "glyphlist.txt")
          # Read as bytes: a text-mode read turns the controlCR glyph's own CR
          # into an LF on Windows, and the values are the glyphs themselves.
          raw = if File.exist?(path)
                  parse(File.binread(path).force_encoding(Encoding::UTF_8))
                else
                  {}
                end
          Ractor.make_shareable(raw)
        end
      end
    end
  end
end
