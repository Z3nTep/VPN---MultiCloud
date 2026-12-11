output "iam_groups" {
  description = "Grupos IAM que simulan las cuentas LL-1, LL-2 y LP"
  value = {
    ll1_shared   = aws_iam_group.ll1_shared.name
    ll2_security = aws_iam_group.ll2_security.name
    lp_prod      = aws_iam_group.lp_prod.name
  }
}

output "iam_users" {
  description = "Usuarios IAM asignados a cada grupo"
  value = {
    ll1_admin   = aws_iam_user.ll1_admin.name
    ll2_auditor = aws_iam_user.ll2_auditor.name
    lp_ops      = aws_iam_user.lp_ops.name
  }
}
