module Varydn
  module Audit
    # Prism helpers shared by the readers. The gem loads whichever prism the
    # running Ruby ships, back to 0.19 in Ruby 3.3, so nothing here may rely
    # on a newer node API.
    module Syntax
      module_function

      # Foo::Bar or ::Foo::Bar, or nil when a part is an expression (`klass::Bar`).
      def constant_name(node)
        case node
        when Prism::ConstantReadNode then node.name.to_s
        when Prism::ConstantPathNode
          return last_part(node) unless node.parent

          head = constant_name(node.parent)
          "#{head}::#{last_part(node)}" if head
        end
      end

      # Prism 0.19 reaches a path's last part through `child`; later versions name it.
      def last_part(node) = (node.respond_to?(:name) ? node.name : node.child.name).to_s
    end
  end
end
