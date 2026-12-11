# locals: user
json.id user[:id]
json.name user[:name]

openapi do
  field :id, Int64
  field :name, String, desc: "Name", eg: "Tom"
end
