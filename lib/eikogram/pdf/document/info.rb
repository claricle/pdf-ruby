# frozen_string_literal: true

module Eikogram
  module Pdf
    class Document
      # Document Info dictionary facade (PDF 1.x metadata on /Info).
      # Also bridges to XMP packet so both metadata representations stay
      # in sync. PDF 2.0 deprecates /Info in favor of XMP-only, but
      # /Info is still required for backward compatibility.
      class Info
        attr_reader :document

        def initialize(document)
          @document = document
        end

        # The /Info fields are plain methods on purpose. A method defined by
        # `define_method` carries the defining block as an unshareable Proc,
        # and Ruby refuses to call it from a worker Ractor ("defined with an
        # un-shareable Proc in a different Ractor").
        def title; info_dict[:Title]; end
        def title=(value); set_info_field(:Title, value); end

        def author; info_dict[:Author]; end
        def author=(value); set_info_field(:Author, value); end

        def subject; info_dict[:Subject]; end
        def subject=(value); set_info_field(:Subject, value); end

        def keywords; info_dict[:Keywords]; end
        def keywords=(value); set_info_field(:Keywords, value); end

        def creator; info_dict[:Creator]; end
        def creator=(value); set_info_field(:Creator, value); end

        def producer; info_dict[:Producer]; end
        def producer=(value); set_info_field(:Producer, value); end

        def creation_date
          info_dict[:CreationDate]
        end

        def creation_date=(value)
          set_info_field(:CreationDate, pdf_date(value))
        end

        def mod_date
          info_dict[:ModDate]
        end

        def mod_date=(value)
          set_info_field(:ModDate, pdf_date(value))
        end

        def trapped
          info_dict[:Trapped]
        end

        def trapped=(value)
          set_info_field(:Trapped, value)
        end

        # Returns the /Info dictionary object (creating one if needed).
        def info_dict
          info_ref = document.trailer && document.trailer[:Info]
          return document.object(info_ref) if info_ref

          info = document.add({}, type: Eikogram::Pdf::Model::Cos::Dictionary)
          if document.trailer
            document.trailer[:Info] = info.ref
          end
          info
        end

        private

        def set_info_field(field, value)
          return if value.nil?

          dict = info_dict
          stored = field == :Trapped ? value : value.to_s
          dict.value[field] = stored
          sync_xmp(field, value)
        end

        def sync_xmp(field, value)
          case field
          when :Title then document.xmp.title = value
          when :Author then document.xmp.creator = value
          when :Subject then document.xmp.description = value
          when :Keywords then document.xmp.keywords = value
          when :Creator then document.xmp.creator_tool = value
          when :Producer then document.xmp.producer = value
          end
        end

        def pdf_date(time)
          return time.to_s if time.is_a?(::String)

          t = time.is_a?(::Time) ? time : Time.now
          utc = t.utc
          "D:#{utc.strftime('%Y%m%d%H%M%S')}+00'00'"
        end
      end
    end
  end
end
