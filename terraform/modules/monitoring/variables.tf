variable "name_prefix" {
  type = string
}

variable "alert_email" {
  type    = string
  default = ""
}

variable "scale_out_cpu_threshold" {
  type    = number
  default = 70
}

variable "scale_in_cpu_threshold" {
  type    = number
  default = 30
}
