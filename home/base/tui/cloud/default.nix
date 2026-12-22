{
  config,
  pkgs,
  pkgs-stable,
  ...
}:
{
  # https://developer.hashicorp.com/terraform/cli/config/config-file
  home.file.".terraformrc".source = ./terraformrc;

  # Keep Modal credentials under XDG_CONFIG_HOME (~/.config/modal/modal.toml)
  # instead of ~/.modal.toml so stateless hosts persist the directory cleanly.
  home.sessionVariables.MODAL_CONFIG_PATH = "${config.xdg.configHome}/modal/modal.toml";

  home.packages = with pkgs; [
    # infrastructure as code
    # pulumi
    # pulumictl
    # tf2pulumi
    # crd2pulumi
    # pulumiPackages.pulumi-random
    # pulumiPackages.pulumi-command
    # pulumiPackages.pulumi-aws-native
    # pulumiPackages.pulumi-language-go
    # pulumiPackages.pulumi-language-python
    # pulumiPackages.pulumi-language-nodejs

    # aws
    awscli2
    ssm-session-manager-plugin # Amazon SSM Session Manager Plugin
    aws-iam-authenticator
    eksctl

    # aliyun
    aliyun-cli
    # digitalocean
    doctl
    # google cloud
    (pkgs-stable.google-cloud-sdk.withExtraComponents (
      with pkgs-stable.google-cloud-sdk.components;
      [
        gke-gcloud-auth-plugin
      ]
    ))
    google-cloud-sql-proxy
    google-alloydb-auth-proxy

    # cloud tools that nix do not have cache for.
    #terraform
    #terraformer # generate terraform configs from existing cloud resources
    #packer # machine image builder
  ];
}
