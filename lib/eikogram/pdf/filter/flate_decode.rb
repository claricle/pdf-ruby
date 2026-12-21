# frozen_string_literal: true

require "zlib"

module Eikogram
  module Pdf
    module Filter
      # FlateDecode (s7.4.8). zlib + optional PNG predictor (s7.4.8.4).
      class FlateDecode
        include Base

        register_as "FlateDecode"

        class << self
          def decoder(bytes, parms, document)
            config = document&.config || Eikogram::Pdf::Configuration::DEFAULTS
            decoded = zlib_inflate(bytes, config["filter.max_decoded_bytes"])
            return decoded unless parms && parms.is_a?(::Hash)

            predictor = parms[:Predictor] || 1
            return decoded unless (10..15).cover?(predictor)

            apply_png_predictor_decode(
              decoded,
              predictor: predictor,
              columns: predictor_dimension(parms, :Columns, 1),
              colors: predictor_dimension(parms, :Colors, 1),
              bits_per_component: predictor_dimension(parms, :BitsPerComponent, 8)
            )
          end

          def encoder(bytes, parms, _document)
            zlib_deflate(bytes)
          end

          private

          def predictor_dimension(parms, key, default)
            value = parms[key]
            return default if value.nil?
            return value if value.is_a?(Integer) && value.positive?

            raise Eikogram::Pdf::FilterError.new("FlateDecode /#{key} must be a positive integer",
                                                 filter_name: "FlateDecode")
          end

          def zlib_inflate(bytes, max_bytes)
            unless max_bytes.is_a?(Integer) && max_bytes >= 0
              raise Eikogram::Pdf::FilterError.new("FlateDecode decoded byte limit must be a non-negative integer",
                                                   filter_name: "FlateDecode")
            end

            decoded = +"".b
            inflater = Zlib::Inflate.new
            # The block form yields bounded chunks (16 KiB in Ruby's
            # zlib), instead of allocating the whole expansion at once.
            append = lambda do |chunk|
              if chunk.bytesize > max_bytes - decoded.bytesize
                raise Eikogram::Pdf::FilterError.new("FlateDecode decoded byte limit exceeded (#{max_bytes})",
                                                     filter_name: "FlateDecode")
              end
              decoded << chunk
            end
            inflater.inflate(bytes, &append)
            inflater.finish(&append) unless inflater.finished?
            decoded
          rescue Zlib::Error => e
            raise Eikogram::Pdf::FilterError.new("FlateDecode inflate failed: #{e.message}",
                                                 filter_name: "FlateDecode")
          ensure
            inflater&.close
          end

          def zlib_deflate(bytes)
            Zlib::Deflate.deflate(bytes)
          rescue Zlib::Error => e
            raise Eikogram::Pdf::FilterError.new("FlateDecode deflate failed: #{e.message}",
                                                 filter_name: "FlateDecode")
          end

          # PNG unfilter (s7.4.8.4 / RFC 2083 6.6).
          # predictor: 10..15 = PNG predictors; we implement the None/Sub/Up/
          # Average/Paeth (filter type byte at start of each row).
          def apply_png_predictor_decode(bytes, predictor:, columns:, colors:, bits_per_component:)
            Eikogram::Pdf::Filter::PNGPredictor.decode(
              bytes, predictor: predictor, columns: columns,
                     colors: colors, bits_per_component: bits_per_component
            )
          end

          def unfilter_row(filter_type, data, prev_row, bpp)
            case filter_type
            when 0 then data
            when 1 then png_sub(data, bpp)
            when 2 then png_up(data, prev_row)
            when 3 then png_average(data, prev_row, bpp)
            when 4 then png_paeth(data, prev_row, bpp)
            else data
            end
          end

          def png_sub(data, bpp)
            bytes = data.dup
            bpp.upto(bytes.length - 1).each do |i|
              bytes[i] = (bytes[i] + bytes[i - bpp]) & 0xFF
            end
            bytes
          end

          def png_up(data, prev_row)
            return data unless prev_row

            bytes = data.dup
            (0...bytes.length).each do |i|
              bytes[i] = (bytes[i] + (prev_row[i] || 0)) & 0xFF
            end
            bytes
          end

          def png_average(data, prev_row, bpp)
            bytes = data.dup
            (0...bytes.length).each do |i|
              left = bytes[i - bpp] || 0
              up = prev_row ? (prev_row[i] || 0) : 0
              bytes[i] = (bytes[i] + ((left + up) / 2)) & 0xFF
            end
            bytes
          end

          def png_paeth(data, prev_row, bpp)
            bytes = data.dup
            (0...bytes.length).each do |i|
              left = bytes[i - bpp] || 0
              up = prev_row ? (prev_row[i] || 0) : 0
              up_left = prev_row ? (prev_row[i - bpp] || 0) : 0
              bytes[i] = (bytes[i] + paeth(left, up, up_left)) & 0xFF
            end
            bytes
          end

          def paeth(a, b, c)
            p = a + b - c
            pa = (p - a).abs
            pb = (p - b).abs
            pc = (p - c).abs
            return a if pa <= pb && pa <= pc
            return b if pb <= pc

            c
          end
        end
      end
    end
  end
end
