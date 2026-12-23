# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        class Font < Eikogram::Pdf::Model::Cos::Dictionary
          arlington_object "FontMap"

          def subtype; self[:Subtype]; end
          def base_font; self[:BaseFont]; end
          def encoding; self[:Encoding]; end
          def first_char; self[:FirstChar]; end
          def last_char; self[:LastChar]; end
          def widths; self[:Widths]; end
          def to_unicode; self[:ToUnicode]; end

          def font_descriptor
            ref = self[:FontDescriptor]
            return nil unless ref

            document ? document.object(ref) : ref
          end

          def embedded?
            return true if type3?

            fd = program_descriptor
            return false unless fd

            !!(fd[:FontFile] || fd[:FontFile2] || fd[:FontFile3])
          end

          def font_program
            return :type3 if type3?

            fd = program_descriptor
            return nil unless fd
            return :type1 if fd[:FontFile]
            return :truetype if fd[:FontFile2]

            stream = fd[:FontFile3]
            return nil unless stream

            case stream[:Subtype]&.to_sym
            when :Type1C then :cff
            when :CIDFontType0C then :cid_cff
            when :OpenType then opentype_program(stream)
            end
          end

          def font_file
            fd = font_descriptor
            return nil unless fd

            fd.value[:FontFile2] || fd.value[:FontFile3] || fd.value[:FontFile]
          end

          def simple?
            [:Type1, :TrueType, :MMType1].include?(subtype&.to_sym)
          end

          def cid?
            subtype&.to_sym == :Type0
          end

          def type3?
            subtype&.to_sym == :Type3
          end

          def descendant_font
            return nil unless cid?

            ref = self[:DescendantFonts]
            return nil unless ref

            arr = if ref.is_a?(Eikogram::Pdf::Model::Reference) && document
                    document.object(ref)
                  else
                    ref
                  end
            return nil unless arr.is_a?(Array) || arr.is_a?(Eikogram::Pdf::Model::PdfArray)

            first = arr[0]
            return nil unless first

            if first.is_a?(Eikogram::Pdf::Model::Reference) && document
              document.object(first)
            else
              first
            end
          end

          def glyph_width(char_code)
            return nil unless widths && first_char && last_char

            idx = char_code - first_char
            return nil if idx.negative? || idx >= widths.length

            widths[idx]
          end

          private

          def program_descriptor
            cid? ? descendant_font&.font_descriptor : font_descriptor
          end

          def opentype_program(stream)
            case stream.decoded_stream.byteslice(0, 4)
            when "OTTO" then :opentype_cff
            when "\x00\x01\x00\x00", "true" then :opentype_truetype
            end
          end
        end
      end
    end
  end
end
