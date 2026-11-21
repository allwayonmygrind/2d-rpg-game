extends Resource

const Category = preload("res://data/mastery/mastery_category.gd")

@export var mastery_id: StringName
@export var display_name: String
@export_multiline var description: String
@export var category: Category
