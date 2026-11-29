# Read-only survey of the open SketchUp model, for the refine skill.
# Pass this whole file as execute_ruby's code. It changes nothing and returns one Hash.
# It stops the heavy sections after ~7 s (execute_ruby's limit is 10 s) and says so in 'truncated'.

model = Sketchup.active_model
t0 = Time.now
budget = 7.0
over = -> { Time.now - t0 > budget }
truncated = []
mm = ->(len) { len.to_mm.round }
plomada = ->(e) { !e.attribute_dictionary('plomada').nil? }

root = model.entities
containers = root.grep(Sketchup::Group) + root.grep(Sketchup::ComponentInstance)
defs = model.definitions.reject(&:image?).select { |d| d.instances.any? }

# --- what sits at the root --------------------------------------------------------
root_types = Hash.new(0)
root.each { |e| root_types[e.typename] += 1 }
generic = /\A(Group|Grupo|Component|Componente|Gruppe|Groupe)?\s*#?\d*\z/i
unnamed = containers.count { |e| e.name.to_s.strip.empty? || e.name.to_s =~ generic }
default_tag = model.layers[0]
untagged = containers.count { |e| e.layer == default_tag }

# --- tags and materials -------------------------------------------------------------
tag_use = Hash.new(0)
root.each { |e| tag_use[e.layer.name] += 1 }
defs.each do |d|
  break truncated << 'tag counts' if over.call
  d.entities.each { |e| tag_use[e.layer.name] += d.instances.size if e.respond_to?(:layer) }
end
tags = model.layers.map do |l|
  folder = l.respond_to?(:folder) && l.folder ? l.folder.name : nil
  { 'name' => l.name, 'visible' => l.visible?, 'folder' => folder, 'uses' => tag_use[l.name] }
end
materials = model.materials.map do |m|
  { 'name' => m.name, 'textured' => !m.texture.nil?, 'alpha' => m.alpha.round(2) }
end

# --- faces: totals, paint, inside-out suspects, heavy definitions ---------------------
faces_total = 0
unpainted = 0
back_only = 0
inside_out = []
heavy = []
signatures = Hash.new(0)
defs.each do |d|
  if over.call
    truncated << 'face survey'
    break
  end
  faces = d.entities.grep(Sketchup::Face)
  n = d.instances.size
  faces_total += faces.size * n
  unpainted += faces.count { |f| f.material.nil? } * n
  back_only += faces.count { |f| f.material.nil? && !f.back_material.nil? } * n
  heavy << { 'definition' => d.name, 'faces' => faces.size, 'instances' => n } if faces.size > 5000
  # most faces pointing at the object's own centre: likely built inside out (heuristic)
  if faces.size.between?(6, 4000)
    c = d.bounds.center
    inward = faces.count do |f|
      v = f.bounds.center - c
      v.length > 1.mm && v.dot(f.normal) < 0
    end
    if inward > faces.size * 0.6
      inside_out << { 'definition' => d.name, 'faces' => faces.size, 'pointing_in' => inward,
                      'plomada' => d.instances.any? { |i| plomada.call(i) } }
    end
  end
  # repeated loose groups: same counts and same local size => probably one component type
  if d.group? && !d.instances.any? { |i| plomada.call(i) }
    b = d.bounds
    dims = [b.width, b.height, b.depth].map { |v| mm.call(v) }.sort
    signatures[[faces.size, d.entities.grep(Sketchup::Edge).size, dims]] += n
  end
end
repeats = signatures.select { |_, copies| copies > 1 }
                    .map { |sig, copies| { 'faces' => sig[0], 'edges' => sig[1], 'size_mm' => sig[2], 'copies' => copies } }
                    .sort_by { |h| -h['copies'] }.first(20)

# --- result ---------------------------------------------------------------------------
units = %w[inches feet millimetres centimetres metres yards][model.options['UnitsOptions']['LengthUnit']]
b = model.bounds
{
  'title' => model.title, 'path' => model.path, 'saved' => !model.path.to_s.empty?, 'modified' => model.modified?,
  'units' => units, 'size_mm' => [mm.call(b.width), mm.call(b.height), mm.call(b.depth)],
  'root' => root_types, 'root_loose_faces' => root.grep(Sketchup::Face).size,
  'root_loose_edges' => root.grep(Sketchup::Edge).size,
  'containers_at_root' => containers.size, 'unnamed_or_generic_names' => unnamed, 'untagged_containers' => untagged,
  'plomada_objects' => containers.count { |e| plomada.call(e) },
  'definitions' => defs.size, 'component_definitions' => defs.count { |d| !d.group? },
  'faces_total' => faces_total, 'faces_unpainted' => unpainted, 'faces_painted_on_back_only' => back_only,
  'inside_out_suspects' => inside_out.first(15), 'heavy_definitions' => heavy.sort_by { |h| -h['faces'] * h['instances'] }.first(10),
  'repeated_groups' => repeats, 'tags' => tags, 'materials' => materials, 'scenes' => model.pages.size,
  'seconds' => (Time.now - t0).round(2), 'truncated' => truncated
}
