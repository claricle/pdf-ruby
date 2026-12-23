# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        class Annotation < Eikogram::Pdf::Model::Cos::Dictionary
          # The /Subtype map lives in the per-Ractor context.
          SUBTYPES = :annotation_subtypes
          private_constant :SUBTYPES

          define_field :Type, type: Symbol, default: :Annot
          define_field :Subtype, type: Symbol, required: true
          define_field :Rect, type: Eikogram::Pdf::Model::Rectangle
          define_field :Contents, type: String
          define_field :P, type: Eikogram::Pdf::Model::Cos::Dictionary, indirect: true
          define_field :NM, type: String
          define_field :M, type: Eikogram::Pdf::Model::Cos::Fields::PDFDate
          define_field :F, type: Integer
          define_field :AP, type: Eikogram::Pdf::Model::Cos::Dictionary
          define_field :AS, type: Symbol
          define_field :Border, type: Eikogram::Pdf::Model::PdfArray
          define_field :C, type: Eikogram::Pdf::Model::PdfArray
          define_field :A, type: Eikogram::Pdf::Model::Cos::Dictionary
          define_field :AA, type: Eikogram::Pdf::Model::Cos::Dictionary
          define_field :StructParent, type: Integer
          define_field :OC, type: Eikogram::Pdf::Model::Cos::Dictionary

          register_type :Annot

          # ---- Accessors ----
          def subtype; self[:Subtype]; end
          def rect; self[:Rect]; end

          def contents
            Eikogram::Pdf::Model::Cos::TextString.decode(self[:Contents])
          end

          def name
            Eikogram::Pdf::Model::Cos::TextString.decode(self[:NM])
          end

          def modified_date; self[:M]; end
          def flags; self[:F] || 0; end
          def color; self[:C]; end
          def border; self[:Border]; end
          def appearance; self[:AP]; end
          def appearance_state; self[:AS]; end
          def action; self[:A]; end
          def additional_actions; self[:AA]; end

          # ---- Page reference ----
          def page
            ref = self[:P]
            return nil unless ref && document

            document.object(ref)
          end

          # ---- Flag predicates ----
          def hidden?; flags.anybits?(1); end
          def print?; flags.anybits?(2); end
          def no_zoom?; flags.anybits?(4); end
          def no_rotate?; flags.anybits?(8); end
          def no_view?; flags.anybits?(16); end
          def read_only?; flags.anybits?(32); end
          def locked?; flags.anybits?(128); end
          def toggle_no_view?; flags.anybits?(256); end
          def locked_contents?; flags.anybits?(512); end

          # ---- Appearance management ----
          def normal_appearance
            ap = appearance
            return nil unless ap

            ap = document.object(ap) if ap.is_a?(Eikogram::Pdf::Model::Reference) && document
            ap && ap[:N]
          end

          def create_appearance_stream
            AppearanceGenerator.for(self, document: document)&.create_appearance
          end

          # ---- Subtype dispatch ----
          class << self
            # The subtype map is CONTEXT: a per-Ractor table seeded from the
            # published global read-only table (a class-level ivar raises
            # Ractor::IsolationError in a worker Ractor).
            def subtype_map
              Eikogram::Pdf.context.registry(SUBTYPES)
            end

            def register_subtype(symbol, klass = self)
              Eikogram::Pdf.context.register(SUBTYPES, symbol, klass)
            end

            def for_subtype(symbol)
              subtype_map[symbol]
            end
          end
        end
      end
    end
  end
end
