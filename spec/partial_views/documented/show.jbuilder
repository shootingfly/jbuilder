post = {id: 1_i64, title: "Hello", score: 9, author: {id: 2_i64, name: "Tom"}, tags: ["a"]}
json.id post[:id]
json.title post[:title]

openapi do
  field :id, Int64
  field :title, String, desc: "Title", eg: "Hello", nullable: false,
    enum: {"hello" => "Greeting", :bye => "Farewell"}
  field :author, Object, desc: "Author" do
    partial "documented/user"
  end
  field :tags, Array(String), optional: true, eg: ["a", :b], ext: {"x-rank" => 1.5, "x-none" => nil, "x-big" => 1_000}
  field :items, Array do
    partial "documented/user.jbuilder"
    field :extra, JSON::Any
  end
  field :untyped
end

json.score post[:score]
json.author do |json|
  json.partial! "documented/user", user: post[:author]
end
json.array!("tags", post[:tags])
json.set!("meta", {"a" => 1})
