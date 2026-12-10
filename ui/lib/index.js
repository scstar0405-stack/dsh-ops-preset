// 宿主侧空壳插件：唯一目的是让 Loader 里有这一条条目，dsh 的客户端模块扫描到它
// 声明的 dsh.client 之后，才会把 lib/client.js 作为浏览器 bundle 提供出来。
// 沟通深度四档的设置读写全部发生在客户端卡里（走 configForms -> ops-prefs 那一行），
// 宿主侧不需要注册任何服务、工具或配置。
export const name = 'ops-preset-ui'

export function apply() {}
