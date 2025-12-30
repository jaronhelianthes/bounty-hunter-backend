from pydantic_settings import BaseSettings

class Settings(BaseSettings):
    supabase_url: str
    supabase_key: str
    github_token: str
    poll_interval_minutes: int = 10
    
    class Config:
        env_file = ".env"

settings = Settings()
