# 数据集与文档管理 API 测试

在内网环境测试 `http://172.16.10.71:8080` 的数据集（知识库）API。

## 快速开始

```bash
chmod +x scripts/test_datasets_api.sh

# 仅测试登录（控制台）
BASE_URL=http://172.16.10.71:8080 \
EMAIL=six@qq.com \
PASSWORD=123456 \
./scripts/test_datasets_api.sh

# 完整测试 datasets API（需 API Key）
BASE_URL=http://172.16.10.71:8080 \
API_KEY=your_dataset_api_key \
./scripts/test_datasets_api.sh
```

## 说明

- Cloud Agent 无法访问 `172.16.x.x` 内网地址，请在能访问该服务的机器上运行脚本。
- 控制台登录（email/password）与知识库 Service API（Bearer API Key）是两套鉴权；`/v1/datasets` 等接口通常需要 **API Key**。
- API Key 获取路径：Dify 控制台 → 知识库 → API 访问 → 创建 API Key。

## 测试覆盖

| 步骤 | 接口 | 说明 |
|------|------|------|
| 1 | `GET /` | 连通性检查 |
| 2 | `POST /console/api/login` | 控制台登录 |
| 3 | `GET /v1/datasets` | 知识库列表 |
| 4 | `GET /datasets` | 兼容旧路径 |
| 5 | `POST /v1/datasets` | 创建测试知识库 |
