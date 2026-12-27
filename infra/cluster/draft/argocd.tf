# Terraform installs Argo CD once and hands it a single "root" Application.
# From there Git is in charge, including of Argo CD's own version and settings.

locals {
  gitops   = "${path.module}/../../gitops"
  versions = yamldecode(file("${local.gitops}/root/values.yaml")).addons
}

resource "helm_release" "argocd" {
  name             = "argo-cd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = local.versions["argo-cd"].version
  values           = [file("${local.gitops}/addons/argo-cd.yaml")]
  timeout          = 900

  lifecycle { ignore_changes = all }

  depends_on = [module.eks, module.karpenter, aws_eks_pod_identity_association.this, aws_vpc_endpoint.gateway]
}

resource "helm_release" "root" {
  name      = "root"
  namespace = "argocd"
  chart     = "${local.gitops}/root-app"

  values = [yamlencode({
    repoURL  = local.p.repo_url
    revision = var.git_revision
    platform = {
      name             = local.p.name
      region           = local.p.region
      accountId        = local.p.account_id
      registry         = local.p.registry
      vpcId            = module.vpc.vpc_id
      clusterEndpoint  = module.eks.cluster_endpoint
      karpenterQueue   = module.karpenter.queue_name
      karpenterRole    = module.karpenter.node_iam_role_name
      telemetryBucket  = local.p.telemetry_bucket
      grafanaParameter = local.p.grafana_parameter
      domain           = local.p.domain
      certificateArn   = local.p.certificate_arn
      githubRepository = local.p.github_repository
      gitlabProject    = local.p.gitlab_project
      cognito          = local.p.cognito
      environments = { for env, e in local.p.environments : env => {
        ordersTable    = e.orders_table
        ordersQueueUrl = e.orders_queue_url
      } }
    }
  })]

  depends_on = [helm_release.argocd]
}
