json.status "draft"
openapi do
  field :status, String, enum: STATUSES
end
