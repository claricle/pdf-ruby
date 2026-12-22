# frozen_string_literal: true

module Eikogram
  module Pdf
    module Arlington
      # Predicate grammar (one component of the TSV model). Each
      # predicate is `fn:Name(args, ...)`. Predicates compose via
      # `&&`, `||`, `!`. The grammar does NOT support operator
      # precedence — every `&&`/`||` must be fully parenthesised.
      module Predicate
        autoload :Lexer, "eikogram/pdf/arlington/predicate/lexer"
        autoload :Parser, "eikogram/pdf/arlington/predicate/parser"
        autoload :AST, "eikogram/pdf/arlington/predicate/ast"
        autoload :Evaluator, "eikogram/pdf/arlington/predicate/evaluator"
        autoload :Context, "eikogram/pdf/arlington/predicate/context"
        autoload :Functions, "eikogram/pdf/arlington/predicate/functions"
      end
    end
  end
end
