# frozen_string_literal: true

module Eikogram
  module Pdf
    module Model
      module Type
        # Action base class (s12.6). Like annotations, action subtypes
        # each have their own TSV (ActionGoTo, ActionURI, ...) so the
        # common fields are hand-coded here.
        class Action < Eikogram::Pdf::Model::Cos::Dictionary
          # The /S subtype map lives in the per-Ractor context.
          SUBTYPES = :action_subtypes
          private_constant :SUBTYPES

          define_field :Type, type: Symbol, default: :Action
          define_field :S, type: Symbol, required: true
          define_field :Next, type: Eikogram::Pdf::Model::PdfArray

          register_type :Action

          def subtype; self[:S]; end
          def next_action; self[:Next]; end

          def next_actions
            value = self[:Next]
            return [] unless value

            value.is_a?(Eikogram::Pdf::Model::PdfArray) ? value.to_a : value
          end

          def goto?
            subtype&.to_sym == :GoTo
          end

          def uri?
            subtype&.to_sym == :URI
          end

          def launch?
            subtype&.to_sym == :Launch
          end

          def javascript?
            subtype&.to_sym == :JavaScript
          end

          def named?
            subtype&.to_sym == :Named
          end

          def uri
            return nil unless uri?

            self[:URI]
          end

          def d
            return nil unless goto?

            self[:D]
          end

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

